import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_cs.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('cs'),
    Locale('en'),
  ];

  /// No description provided for @appSlogan.
  ///
  /// In en, this message translates to:
  /// **'Make wishes happen.'**
  String get appSlogan;

  /// No description provided for @getStarted.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get getStarted;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @alreadyHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get alreadyHaveAccount;

  /// No description provided for @betterTogether.
  ///
  /// In en, this message translates to:
  /// **'Better together.'**
  String get betterTogether;

  /// No description provided for @familyDescription.
  ///
  /// In en, this message translates to:
  /// **'Connect with your loved ones and discover what makes them happy.'**
  String get familyDescription;

  /// No description provided for @createFamily.
  ///
  /// In en, this message translates to:
  /// **'Create a family'**
  String get createFamily;

  /// No description provided for @joinFamily.
  ///
  /// In en, this message translates to:
  /// **'Join a family'**
  String get joinFamily;

  /// No description provided for @maybeLater.
  ///
  /// In en, this message translates to:
  /// **'Maybe later'**
  String get maybeLater;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @wishes.
  ///
  /// In en, this message translates to:
  /// **'Wishes'**
  String get wishes;

  /// No description provided for @explore.
  ///
  /// In en, this message translates to:
  /// **'Explore'**
  String get explore;

  /// No description provided for @family.
  ///
  /// In en, this message translates to:
  /// **'Family'**
  String get family;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @myWishes.
  ///
  /// In en, this message translates to:
  /// **'My wishes'**
  String get myWishes;

  /// No description provided for @myReservations.
  ///
  /// In en, this message translates to:
  /// **'My reservations'**
  String get myReservations;

  /// No description provided for @myFamily.
  ///
  /// In en, this message translates to:
  /// **'My family'**
  String get myFamily;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @lightTheme.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get lightTheme;

  /// No description provided for @darkTheme.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get darkTheme;

  /// No description provided for @systemTheme.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get systemTheme;

  /// No description provided for @systemLanguage.
  ///
  /// In en, this message translates to:
  /// **'System language'**
  String get systemLanguage;

  /// No description provided for @welcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Unwrap'**
  String get welcome;

  /// No description provided for @homeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Little wishes, unforgettable moments.'**
  String get homeSubtitle;

  /// No description provided for @comingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get comingSoon;

  /// No description provided for @previewNotice.
  ///
  /// In en, this message translates to:
  /// **'Local preview. Accounts and family invitations will be available when the server is connected.'**
  String get previewNotice;

  /// No description provided for @continueLabel.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueLabel;

  /// No description provided for @restartOnboarding.
  ///
  /// In en, this message translates to:
  /// **'Show onboarding again'**
  String get restartOnboarding;

  /// No description provided for @addWish.
  ///
  /// In en, this message translates to:
  /// **'Add wish'**
  String get addWish;

  /// No description provided for @wishName.
  ///
  /// In en, this message translates to:
  /// **'Wish name'**
  String get wishName;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @noWishes.
  ///
  /// In en, this message translates to:
  /// **'No wishes yet'**
  String get noWishes;

  /// No description provided for @removeWish.
  ///
  /// In en, this message translates to:
  /// **'Remove wish'**
  String get removeWish;

  /// No description provided for @searchProducts.
  ///
  /// In en, this message translates to:
  /// **'Product discovery is coming soon.'**
  String get searchProducts;

  /// No description provided for @authRegister.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get authRegister;

  /// No description provided for @authRegisterSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Start sharing wishes with the people you love.'**
  String get authRegisterSubtitle;

  /// No description provided for @authLoginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome back to Unwrap.'**
  String get authLoginSubtitle;

  /// No description provided for @authName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get authName;

  /// No description provided for @authEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get authEmail;

  /// No description provided for @authPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPassword;

  /// No description provided for @authPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'At least 6 characters'**
  String get authPasswordHint;

  /// No description provided for @authInvalidInput.
  ///
  /// In en, this message translates to:
  /// **'Check your name, email and password.'**
  String get authInvalidInput;

  /// No description provided for @authInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Incorrect email or password.'**
  String get authInvalidCredentials;

  /// No description provided for @authEmailExists.
  ///
  /// In en, this message translates to:
  /// **'This email is already registered.'**
  String get authEmailExists;

  /// No description provided for @authServerError.
  ///
  /// In en, this message translates to:
  /// **'Could not complete the request. Check the server connection.'**
  String get authServerError;

  /// No description provided for @authGuest.
  ///
  /// In en, this message translates to:
  /// **'Continue without an account'**
  String get authGuest;

  /// No description provided for @authSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get authSignOut;

  /// No description provided for @authLocalNotice.
  ///
  /// In en, this message translates to:
  /// **'Local guest wishes are kept separately.'**
  String get authLocalNotice;

  /// No description provided for @authRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not verify the saved session. Please try again.'**
  String get authRestoreFailed;

  /// No description provided for @authRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get authRetry;

  /// No description provided for @familyAccountRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in to create or join a family.'**
  String get familyAccountRequired;

  /// No description provided for @familyInvite.
  ///
  /// In en, this message translates to:
  /// **'Invite member'**
  String get familyInvite;

  /// No description provided for @familyInviteHint.
  ///
  /// In en, this message translates to:
  /// **'One-time code valid for 7 days.'**
  String get familyInviteHint;

  /// No description provided for @familyCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get familyCopy;

  /// No description provided for @familyCode.
  ///
  /// In en, this message translates to:
  /// **'Invitation code'**
  String get familyCode;

  /// No description provided for @familyName.
  ///
  /// In en, this message translates to:
  /// **'Family name'**
  String get familyName;

  /// No description provided for @familyLeave.
  ///
  /// In en, this message translates to:
  /// **'Leave family'**
  String get familyLeave;

  /// No description provided for @familyLeaveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to leave this family?'**
  String get familyLeaveConfirm;

  /// No description provided for @familyInvalidName.
  ///
  /// In en, this message translates to:
  /// **'Enter a name of 1–80 characters.'**
  String get familyInvalidName;

  /// No description provided for @familyInvalidInvite.
  ///
  /// In en, this message translates to:
  /// **'This invitation is invalid or expired.'**
  String get familyInvalidInvite;

  /// No description provided for @familyAlreadyMember.
  ///
  /// In en, this message translates to:
  /// **'You are already a member.'**
  String get familyAlreadyMember;

  /// No description provided for @familyEmpty.
  ///
  /// In en, this message translates to:
  /// **'You are not in a family yet.'**
  String get familyEmpty;

  /// No description provided for @familyOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get familyOwner;

  /// No description provided for @familyMember.
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get familyMember;

  /// No description provided for @familyWishes.
  ///
  /// In en, this message translates to:
  /// **'Family wishes'**
  String get familyWishes;

  /// No description provided for @wishPrivate.
  ///
  /// In en, this message translates to:
  /// **'Private wish'**
  String get wishPrivate;

  /// No description provided for @wishEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit wish'**
  String get wishEdit;

  /// No description provided for @wishDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove this wish permanently?'**
  String get wishDeleteConfirm;

  /// No description provided for @wishPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get wishPending;

  /// No description provided for @wishInvitation.
  ///
  /// In en, this message translates to:
  /// **'You were invited to share this wish.'**
  String get wishInvitation;

  /// No description provided for @wishAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get wishAccept;

  /// No description provided for @wishDecline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get wishDecline;

  /// No description provided for @wishPrice.
  ///
  /// In en, this message translates to:
  /// **'Price (optional)'**
  String get wishPrice;

  /// No description provided for @wishCurrency.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get wishCurrency;

  /// No description provided for @wishNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get wishNote;

  /// No description provided for @wishLink.
  ///
  /// In en, this message translates to:
  /// **'Product link'**
  String get wishLink;

  /// No description provided for @wishImage.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get wishImage;

  /// No description provided for @wishInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check this value.'**
  String get wishInvalid;

  /// No description provided for @wishShared.
  ///
  /// In en, this message translates to:
  /// **'Shared wish'**
  String get wishShared;

  /// No description provided for @wishSharedHint.
  ///
  /// In en, this message translates to:
  /// **'Selected members must accept. Editing asks them to confirm again.'**
  String get wishSharedHint;

  /// No description provided for @wishLocal.
  ///
  /// In en, this message translates to:
  /// **'Local guest wishes are kept separately.'**
  String get wishLocal;

  /// No description provided for @wishPreviewImage.
  ///
  /// In en, this message translates to:
  /// **'Load image'**
  String get wishPreviewImage;

  /// No description provided for @wishChoosePhoto.
  ///
  /// In en, this message translates to:
  /// **'Choose a photo'**
  String get wishChoosePhoto;

  /// No description provided for @wishPhotoOptional.
  ///
  /// In en, this message translates to:
  /// **'Optional · from your device'**
  String get wishPhotoOptional;

  /// No description provided for @wishChangePhoto.
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get wishChangePhoto;

  /// No description provided for @wishRemovePhoto.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get wishRemovePhoto;

  /// No description provided for @wishPhotoError.
  ///
  /// In en, this message translates to:
  /// **'Could not load the photo. Try a JPEG or PNG.'**
  String get wishPhotoError;

  /// No description provided for @wishVisibility.
  ///
  /// In en, this message translates to:
  /// **'Who can see this wish?'**
  String get wishVisibility;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['cs', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'cs':
      return AppLocalizationsCs();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
