import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';

class WishPanel extends StatefulWidget {
  const WishPanel({super.key, required this.account});
  final AuthSession account;
  @override
  State<WishPanel> createState() => _WishPanelState();
}

class _WishPanelState extends State<WishPanel> {
  List<dynamic> _wishes = [], _families = [];
  String? _user;
  int _revision = 0;
  bool _busy = false, _failed = false, _mine = true;
  Map<String, String> get _headers => {'Authorization': 'Bearer ${widget.account.token}', 'Content-Type': 'application/json'};
  Uri _uri(String path) => Uri.parse('$apiBase/api/v1/$path');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _busy = true; _failed = false; });
    try {
      final responses = await Future.wait([
        http.get(_uri('wishes'), headers: _headers),
        http.get(_uri('families'), headers: _headers),
      ]).timeout(const Duration(seconds: 10));
      if (responses.any((r) => r.statusCode != 200)) throw StateError('request');
      final data = jsonDecode(responses[0].body) as Map<String, dynamic>;
      if (mounted) setState(() {
        _revision++;
        _user = data['user_id'] as String;
        _wishes = data['wishes'] as List<dynamic>;
        _families = jsonDecode(responses[1].body) as List<dynamic>;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _mutate(String method, String path, [Map<String, dynamic>? data]) async {
    if (_busy) return;
    setState(() { _busy = true; _failed = false; });
    try {
      final request = http.Request(method, _uri(path))..headers.addAll(_headers);
      if (data != null) request.body = jsonEncode(data);
      final response = await request.send().timeout(const Duration(seconds: 30));
      await response.stream.drain<void>().timeout(const Duration(seconds: 10));
      if (response.statusCode != 201 && response.statusCode != 204) throw StateError('request');
      if (mounted) await _load();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? wish]) async {
    final result = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
      fullscreenDialog: true, builder: (_) => _WishEditor(wish: wish, families: _families, user: _user!, headers: _headers)));
    if (!mounted || result == null) return;
    await _mutate(wish == null ? 'POST' : 'PUT', wish == null ? 'wishes' : 'wishes/${wish['id']}', result);
  }

  Future<void> _remove(String id) async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text(l.removeWish), content: Text(l.wishDeleteConfirm), actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l.removeWish)),
      ]));
    if (mounted && confirmed == true) await _mutate('DELETE', 'wishes/$id');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final visible = _wishes.where((w) {
      final mine = (w['recipients'] as List).any((r) => r['id'] == _user);
      return mine == _mine;
    });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: Text(l.wishes, style: theme.textTheme.headlineMedium)),
        IconButton(onPressed: _busy ? null : _load, tooltip: l.authRetry, icon: const Icon(Icons.refresh))]),
      const SizedBox(height: 16),
      SegmentedButton<bool>(segments: [ButtonSegment(value: true, label: Text(l.myWishes)),
        ButtonSegment(value: false, label: Text(l.familyWishes))], selected: {_mine},
        onSelectionChanged: (v) => setState(() => _mine = v.first)),
      const SizedBox(height: 24),
      if (_busy) const LinearProgressIndicator(),
      if (_failed) Text(l.authServerError, style: TextStyle(color: theme.colorScheme.error)),
      if (!_busy && !_failed && visible.isEmpty) Text(l.noWishes),
      for (final raw in visible) Padding(padding: const EdgeInsets.only(bottom: 16),
        child: _card(raw as Map<String, dynamic>)),
      if (_mine) FilledButton.icon(onPressed: _busy || _user == null ? null : () => _edit(),
        icon: const Icon(Icons.add), label: Text(l.addWish)),
    ]);
  }

  Widget _card(Map<String, dynamic> w) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final recipients = w['recipients'] as List;
    final names = recipients.map((r) => '${r['display_name']}${r['accepted'] == true ? '' : ' (${l.wishPending})'}').join(', ');
    final families = _families.where((f) => f['id'] == w['family_id']);
    final price = w['price_minor'] as num?;
    return Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [const Icon(Icons.card_giftcard_outlined), const SizedBox(width: 12),
        Expanded(child: Text(w['title'] as String, style: theme.textTheme.titleLarge)),
        if (w['can_edit'] == true) ...[
          IconButton(onPressed: _busy ? null : () => _edit(w), tooltip: l.wishEdit, icon: const Icon(Icons.edit_outlined)),
          IconButton(onPressed: _busy ? null : () => _remove(w['id'] as String), tooltip: l.removeWish, icon: const Icon(Icons.delete_outline)),
        ]]),
      if (w['has_photo'] == true) Padding(padding: const EdgeInsets.only(bottom: 12), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: AspectRatio(aspectRatio: 16/9, child: _ServerPhoto(key: ValueKey('${w['id']}:$_revision'), id: w['id'] as String, headers: _headers)))),
      if (price != null) Text(NumberFormat.simpleCurrency(locale: l.localeName, name: w['currency'] as String).format(price / 100)),
      const SizedBox(height: 8),
      Text(families.isEmpty ? l.wishPrivate : families.first['name'] as String),
      Text(names),
      if ((w['note'] as String).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(w['note'] as String)),
      for (final entry in {'product_url': l.wishLink}.entries)
        if ((w[entry.key] as String).isNotEmpty) TextButton.icon(onPressed: () => Clipboard.setData(ClipboardData(text: w[entry.key] as String)), icon: const Icon(Icons.copy, size: 16), label: Text('${l.familyCopy}: ${entry.value}')),
      if ((w['image_url'] as String).startsWith('https://'))
        TextButton.icon(onPressed: () => showDialog<void>(context: context, builder: (context) => AlertDialog(
          title: Text(l.wishImage), content: SizedBox(width: 300, height: 240, child: Image.network(w['image_url'] as String, fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => Center(child: Text(l.authServerError)))),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel))])),
          icon: const Icon(Icons.image_outlined), label: Text(l.wishPreviewImage)),
      if (w['pending_for_me'] == true) ...[
        const SizedBox(height: 12), Text(l.wishInvitation), const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 12, children: [
          FilledButton(onPressed: _busy ? null : () => _mutate('POST', 'wishes/${w['id']}/decision', {'accept': true}), child: Text(l.wishAccept)),
          OutlinedButton(onPressed: _busy ? null : () => _mutate('POST', 'wishes/${w['id']}/decision', {'accept': false}), child: Text(l.wishDecline)),
        ]),
      ],
    ])));
  }
}

class _WishEditor extends StatefulWidget {
  const _WishEditor({required this.wish, required this.families, required this.user, required this.headers});
  final Map<String, dynamic>? wish;
  final List<dynamic> families;
  final String user;
  final Map<String, String> headers;
  @override
  State<_WishEditor> createState() => _WishEditorState();
}

class _WishEditorState extends State<_WishEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title, _note, _price, _link;
  late String _currency;
  Uint8List? _photo;
  bool _removePhoto = false, _picking = false, _shared = false;
  bool get _hasExisting => !_removePhoto && (widget.wish?['has_photo'] == true || (widget.wish?['image_url'] as String? ?? '').isNotEmpty);

  Future<void> _pickPhoto() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
      if (file == null) return;
      if (await file.length() > 25 * 1024 * 1024) throw StateError('size');
      final bytes = await compute(_preparePhoto, await file.readAsBytes());
      if (mounted) setState(() { _photo = bytes; _removePhoto = false; });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.wishPhotoError)));
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }
  String? _family;
  final Set<String> _recipients = {};
  @override
  void initState() {
    super.initState();
    final w = widget.wish;
    _title = TextEditingController(text: w?['title'] as String?);
    _note = TextEditingController(text: w?['note'] as String?);
    _link = TextEditingController(text: w?['product_url'] as String?);
    _price = TextEditingController(text: w?['price_minor'] == null ? '' : ((w!['price_minor'] as num)/100).toStringAsFixed(2));
    _currency = w?['currency'] as String? ?? 'CZK';
    _family = w?['family_id'] as String?;
    for (final r in (w?['recipients'] as List? ?? [])) {
      if (r['id'] != widget.user) _recipients.add(r['id'] as String);
    }
    _shared = _recipients.isNotEmpty;
  }
  @override
  void dispose() {
    for (final c in [_title, _note, _link, _price]) { c.dispose(); }
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final families = widget.families.where((f) => f['id'] == _family);
    final members = families.isEmpty ? <dynamic>[] : families.first['members'] as List<dynamic>;
    String? urlValidator(String? value) {
      final s = value?.trim() ?? '';
      if (s.isEmpty) return null;
      final uri = Uri.tryParse(s);
      return uri != null && ['https','http'].contains(uri.scheme) && uri.host.isNotEmpty && s.length <= 2048 ? null : l.wishInvalid;
    }
    final theme = Theme.of(context);
    final hasPhoto = _photo != null || _hasExisting;
    return Scaffold(
      appBar: AppBar(title: Text(widget.wish == null ? l.addWish : l.wishEdit)),
      body: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Form(key: _form, child: ListView(padding: const EdgeInsets.fromLTRB(24, 12, 24, 32), children: [
          InkWell(borderRadius: BorderRadius.circular(20), onTap: _picking ? null : _pickPhoto,
            child: Container(height: 190, decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: theme.colorScheme.outline)), clipBehavior: Clip.antiAlias,
              child: _picking ? const Center(child: CircularProgressIndicator()) : _photo != null ? Image.memory(_photo!, fit: BoxFit.contain) : _hasExisting && widget.wish?['has_photo'] == true ? _ServerPhoto(id: widget.wish!['id'] as String, headers: widget.headers) : Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.add_photo_alternate_outlined, size: 38, color: theme.colorScheme.primary), const SizedBox(height: 12), Text(l.wishChoosePhoto), const SizedBox(height: 4), Text(l.wishPhotoOptional, style: theme.textTheme.bodySmall)])))),
          if (hasPhoto) Wrap(alignment: WrapAlignment.center, spacing: 16, children: [
            TextButton(onPressed: _picking ? null : _pickPhoto, child: Text(l.wishChangePhoto)),
            TextButton(onPressed: _picking ? null : () => setState(() { _photo = null; _removePhoto = true; }), child: Text(l.wishRemovePhoto)),
          ]),
          const SizedBox(height: 24),
          TextFormField(controller: _title, maxLength: 160, decoration: InputDecoration(labelText: l.wishName, counterText: ''), validator: (v) => v == null || v.trim().isEmpty ? l.wishInvalid : null),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: TextFormField(controller: _price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: l.wishPrice), validator: (v) {
              final s = v?.trim().replaceAll(',', '.') ?? '';
              if (s.isEmpty) return null;
              final n = double.tryParse(s);
              return n == null || !n.isFinite || n < 0 || n > 100000000 || !RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(s) ? l.wishInvalid : null;
            })),
            const SizedBox(width: 12),
            SizedBox(width: 108, child: DropdownButtonFormField<String>(initialValue: _currency, decoration: InputDecoration(labelText: l.wishCurrency), items: [for (final c in ['CZK','EUR','USD','GBP']) DropdownMenuItem(value: c, child: Text(c))], onChanged: (v) => setState(() => _currency = v!))),
          ]),
          const SizedBox(height: 16),
          TextFormField(controller: _note, maxLength: 2000, maxLines: 3, decoration: InputDecoration(labelText: l.wishNote, counterText: '')),
          const SizedBox(height: 16),
          TextFormField(controller: _link, keyboardType: TextInputType.url, decoration: InputDecoration(labelText: l.wishLink, prefixIcon: const Icon(Icons.link)), validator: urlValidator),
          const SizedBox(height: 28),
          Text(l.wishVisibility, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(initialValue: _family ?? '', isExpanded: true, decoration: InputDecoration(labelText: l.family), items: [DropdownMenuItem(value: '', child: Text(l.wishPrivate)), for (final f in widget.families) DropdownMenuItem(value: f['id'] as String, child: Text(f['name'] as String))], onChanged: (v) => setState(() { _family = v == '' ? null : v; _recipients.clear(); _shared = false; })),
          if (members.any((m) => m['id'] != widget.user)) ...[
            const SizedBox(height: 12),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(l.wishShared), value: _shared, onChanged: (v) => setState(() { _shared = v; if (!v) _recipients.clear(); })),
            if (_shared) ...[
              Text(l.wishSharedHint, style: theme.textTheme.bodySmall),
              for (final m in members.where((m) => m['id'] != widget.user)) CheckboxListTile(contentPadding: EdgeInsets.zero, title: Text(m['display_name'] as String), value: _recipients.contains(m['id']), onChanged: (v) => setState(() { if (v == true) { _recipients.add(m['id'] as String); } else { _recipients.remove(m['id']); } })),
            ],
          ],
          const SizedBox(height: 28),
          FilledButton(onPressed: _picking || (_shared && _recipients.isEmpty) ? null : () {
            if (!_form.currentState!.validate()) return;
            final price = double.tryParse(_price.text.trim().replaceAll(',', '.'));
            Navigator.pop(context, <String, dynamic>{'title': _title.text.trim(), 'note': _note.text.trim(), 'product_url': _link.text.trim(), 'photo': _photo == null ? null : base64Encode(_photo!), 'remove_photo': _removePhoto, 'price_minor': price == null ? null : (price*100).round(), 'currency': _currency, 'family_id': _family, 'recipients': _recipients.toList()});
          }, child: Text(l.save)),
        ])),
      ))),
    );
  }
}

Uint8List _preparePhoto(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw StateError('Unsupported image');
  final oriented = img.bakeOrientation(decoded);
  final resized = oriented.width > 1600 || oriented.height > 1600
      ? img.copyResize(oriented, width: oriented.width >= oriented.height ? 1600 : null, height: oriented.height > oriented.width ? 1600 : null)
      : oriented;
  final clean = img.Image(width: resized.width, height: resized.height, numChannels: 3);
  img.fill(clean, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(clean, resized);
  final result = img.encodeJpg(clean, quality: 82);
  if (result.length > 2000000) throw StateError('Image too large');
  return result;
}

class _ServerPhoto extends StatefulWidget {
  const _ServerPhoto({super.key, required this.id, required this.headers});
  final String id;
  final Map<String, String> headers;
  @override
  State<_ServerPhoto> createState() => _ServerPhotoState();
}

class _ServerPhotoState extends State<_ServerPhoto> {
  late final Future<Uint8List> _bytes = _loadPhoto();

  Future<Uint8List> _loadPhoto() async {
    final response = await http.get(Uri.parse('$apiBase/api/v1/wishes/${widget.id}/photo'), headers: widget.headers).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw StateError('Photo unavailable');
    return response.bodyBytes;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: _bytes,
    builder: (context, snapshot) {
      if (snapshot.hasError) return Center(child: Text(AppLocalizations.of(context)!.wishPhotoError));
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      return Image.memory(snapshot.data!, fit: BoxFit.contain, errorBuilder: (context, error, stackTrace) => Center(child: Text(AppLocalizations.of(context)!.wishPhotoError)));
    },
  );
}
