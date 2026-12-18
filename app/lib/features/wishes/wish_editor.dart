import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../l10n/app_localizations.dart';
import 'wish_photo.dart';
import '../events/event_models.dart';
import 'package:intl/intl.dart';

class WishEditor extends StatefulWidget {
  const WishEditor({
    super.key,
    required this.wish,
    this.draft,
    required this.families,
    required this.user,
    required this.headers,
  });
  final Map<String, dynamic>? wish;

  // Catalog products prefill a new wish without turning it into an edit.
  final Map<String, dynamic>? draft;
  final List<dynamic> families;
  final String user;
  final Map<String, String> headers;

  @override
  State<WishEditor> createState() => _WishEditorState();
}

class _WishEditorState extends State<WishEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _note;
  late final TextEditingController _price;
  late final TextEditingController _link;
  late String _currency;
  Uint8List? _photo;
  bool _removePhoto = false;
  bool _picking = false;
  bool _shared = false;
  bool _public = false;
  String get _existingImageUrl =>
      (widget.wish ?? widget.draft)?['image_url'] as String? ?? '';

  bool get _hasExisting =>
      !_removePhoto &&
      (widget.wish?['has_photo'] == true || _existingImageUrl.isNotEmpty);

  Future<void> _pickPhoto() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (file == null) return;
      if (await file.length() > 25 * 1024 * 1024) throw StateError('size');
      final bytes = await compute(preparePhoto, await file.readAsBytes());
      if (mounted)
        setState(() {
          _photo = bytes;
          _removePhoto = false;
        });
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.wishPhotoError)),
        );
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  String? _family;
  String? _event;
  final Set<String> _recipients = {};

  @override
  void initState() {
    super.initState();
    final w = widget.wish ?? widget.draft;
    _title = TextEditingController(text: w?['title'] as String?);
    _note = TextEditingController(text: w?['note'] as String?);
    _link = TextEditingController(text: w?['product_url'] as String?);
    _price = TextEditingController(
      text: w?['price_minor'] == null
          ? ''
          : ((w!['price_minor'] as num) / 100).toStringAsFixed(2),
    );
    _currency = w?['currency'] as String? ?? 'CZK';
    _family = w?['family_id'] as String?;
    // New personal wishes are shared across families by default.
    // Existing private wishes and event drafts retain their visibility.
    _public = widget.wish == null
        ? _family == null
        : w?['public_shared'] == true;
    _event = w?['event_id'] as String?;
    final matchingFamilies = widget.families.where(
      (family) => family['id'] == _family,
    );
    if (_family != null && matchingFamilies.isEmpty) {
      _family = null;
      _event = null;
    } else if (_event != null && matchingFamilies.isNotEmpty) {
      final events = matchingFamilies.first['events'] as List? ?? [];
      if (!events.any((event) => event['id'] == _event)) _event = null;
    }
    for (final r in (w?['recipients'] as List? ?? [])) {
      if (_family != null && r['id'] != widget.user)
        _recipients.add(r['id'] as String);
    }
    _shared = _recipients.isNotEmpty;
  }

  @override
  void dispose() {
    for (final c in [_title, _note, _link, _price]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _validateUrl(String? value, AppLocalizations l) {
    final url = value?.trim() ?? '';
    if (url.isEmpty) return null;

    final uri = Uri.tryParse(url);
    final valid =
        uri != null &&
        ['https', 'http'].contains(uri.scheme) &&
        uri.host.isNotEmpty &&
        url.length <= 2048;

    return valid ? null : l.wishInvalid;
  }

  String? _validatePrice(String? value, AppLocalizations l) {
    final text = value?.trim().replaceAll(',', '.') ?? '';
    if (text.isEmpty) return null;

    final price = double.tryParse(text);
    final valid =
        price != null &&
        price.isFinite &&
        price >= 0 &&
        price <= 100000000 &&
        RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(text);

    return valid ? null : l.wishInvalid;
  }

  // Keep the existing photo unless the user replaces or removes it.
  Widget _photoPreview(BuildContext context, AppLocalizations l) {
    if (_picking) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_photo != null) {
      return Image.memory(_photo!, fit: BoxFit.contain);
    }
    if (_hasExisting && widget.wish?['has_photo'] == true) {
      return ServerPhoto(
        id: widget.wish!['id'] as String,
        headers: widget.headers,
      );
    }

    if (_hasExisting && isCatalogImage(_existingImageUrl)) {
      return CatalogPhoto(url: _existingImageUrl);
    }

    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.add_photo_alternate_outlined,
            size: 38,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Text(l.wishChoosePhoto),
          const SizedBox(height: 4),
          Text(l.wishPhotoOptional, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _photoSection(BuildContext context, AppLocalizations l) {
    final theme = Theme.of(context);
    return Column(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _picking ? null : _pickPhoto,
          child: Container(
            height: 190,
            width: double.infinity,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: theme.colorScheme.outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: _photoPreview(context, l),
          ),
        ),
        if (_photo != null || _hasExisting)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 16,
            children: [
              TextButton(
                onPressed: _picking ? null : _pickPhoto,
                child: Text(l.wishChangePhoto),
              ),
              TextButton(
                onPressed: _picking
                    ? null
                    : () {
                        setState(() {
                          _photo = null;
                          _removePhoto = true;
                        });
                      },
                child: Text(l.wishRemovePhoto),
              ),
            ],
          ),
      ],
    );
  }

  // Prices are transmitted as integer minor units to avoid database rounding.
  void _save() {
    if (!_form.currentState!.validate()) return;
    final price = double.tryParse(_price.text.trim().replaceAll(',', '.'));

    Navigator.pop(context, <String, dynamic>{
      'title': _title.text.trim(),
      'note': _note.text.trim(),
      'product_url': _link.text.trim(),
      'photo': _photo == null ? null : base64Encode(_photo!),
      'remove_photo': _removePhoto,
      if (widget.wish == null && !_removePhoto && _photo == null)
        'image_url': isCatalogImage(_existingImageUrl) ? _existingImageUrl : '',
      'price_minor': price == null ? null : (price * 100).round(),
      'currency': _currency,
      'public_shared': _public,
      'family_id': _family,
      'event_id': _event,
      'recipients': _recipients.toList(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final families = widget.families.where((f) => f['id'] == _family);
    final members = families.isEmpty
        ? <dynamic>[]
        : families.first['members'] as List<dynamic>;
    final events = families.isEmpty
        ? <FamilyEvent>[]
        : (families.first['events'] as List? ?? [])
              .map((item) => FamilyEvent.fromJson(item as Map<String, dynamic>))
              .toList();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.wish == null ? l.addWish : l.wishEdit)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                children: [
                  _photoSection(context, l),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _title,
                    maxLength: 160,
                    decoration: InputDecoration(
                      labelText: l.wishName,
                      counterText: '',
                    ),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? l.wishInvalid : null,
                  ),
                  const SizedBox(height: 18),
                  Text(l.wishVisibility, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _public ? 'public' : _family ?? '',
                    isExpanded: true,
                    decoration: const InputDecoration(),
                    items: [
                      DropdownMenuItem(
                        value: 'public',
                        child: Text(
                          l.wishPublic,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(value: '', child: Text(l.wishPrivate)),
                      for (final f in widget.families)
                        DropdownMenuItem(
                          value: f['id'] as String,
                          child: Text(f['name'] as String),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      _public = v == 'public';
                      _family = _public || v == '' ? null : v;
                      _event = null;
                      _recipients.clear();
                      _shared = false;
                    }),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _public
                        ? l.wishPublicHint
                        : _family == null
                        ? l.wishPrivateHint
                        : l.wishFamilyHint,
                    style: theme.textTheme.bodySmall,
                  ),
                  if (events.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey(_family),
                      initialValue: events.any((event) => event.id == _event)
                          ? _event ?? ''
                          : '',
                      isExpanded: true,
                      decoration: InputDecoration(labelText: l.eventOccasion),
                      items: [
                        DropdownMenuItem(value: '', child: Text(l.eventNone)),
                        for (final event in events)
                          DropdownMenuItem(
                            value: event.id,
                            child: Text(
                              '${event.title} · ${DateFormat.Md(l.localeName).format(event.date)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() {
                        _event = value == '' ? null : value;
                      }),
                    ),
                  ],
                  if (members.any((m) => m['id'] != widget.user)) ...[
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l.wishShared),
                      value: _shared,
                      onChanged: (v) => setState(() {
                        _shared = v;
                        if (!v) _recipients.clear();
                      }),
                    ),
                    if (_shared) ...[
                      Text(l.wishSharedHint, style: theme.textTheme.bodySmall),
                      for (final m in members.where(
                        (m) => m['id'] != widget.user,
                      ))
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(m['display_name'] as String),
                          value: _recipients.contains(m['id']),
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              _recipients.add(m['id'] as String);
                            } else {
                              _recipients.remove(m['id']);
                            }
                          }),
                        ),
                    ],
                  ],
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _price,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(labelText: l.wishPrice),
                          validator: (value) => _validatePrice(value, l),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 108,
                        child: DropdownButtonFormField<String>(
                          initialValue: _currency,
                          decoration: InputDecoration(
                            labelText: l.wishCurrency,
                          ),
                          items: [
                            for (final c in ['CZK', 'EUR', 'USD', 'GBP'])
                              DropdownMenuItem(value: c, child: Text(c)),
                          ],
                          onChanged: (v) => setState(() => _currency = v!),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _note,
                    maxLength: 2000,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: l.wishNote,
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _link,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      labelText: l.wishLink,
                      prefixIcon: const Icon(Icons.link),
                    ),
                    validator: (value) => _validateUrl(value, l),
                  ),
                  const SizedBox(height: 28),
                  FilledButton(
                    onPressed: _picking || (_shared && _recipients.isEmpty)
                        ? null
                        : _save,
                    child: Text(l.save),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
