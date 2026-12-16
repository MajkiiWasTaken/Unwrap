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
  /// **'This one-time code is valid for 24 hours. Creating a new code replaces the previous one.'**
  String get familyInviteHint;

  /// No description provided for @familyCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get familyCopy;

  /// No description provided for @familyCode.
  ///
  /// In en, this message translates to:
  /// **'Six-character code'**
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

  /// No description provided for @reservationReserve.
  ///
  /// In en, this message translates to:
  /// **'I’ll buy this gift'**
  String get reservationReserve;

  /// No description provided for @reservationMine.
  ///
  /// In en, this message translates to:
  /// **'Reserved by you'**
  String get reservationMine;

  /// No description provided for @reservationTaken.
  ///
  /// In en, this message translates to:
  /// **'Someone has already reserved this gift'**
  String get reservationTaken;

  /// No description provided for @reservationBoughtByMe.
  ///
  /// In en, this message translates to:
  /// **'Purchased by you'**
  String get reservationBoughtByMe;

  /// No description provided for @reservationBought.
  ///
  /// In en, this message translates to:
  /// **'This gift has been purchased'**
  String get reservationBought;

  /// No description provided for @reservationMarkPurchased.
  ///
  /// In en, this message translates to:
  /// **'Mark as purchased'**
  String get reservationMarkPurchased;

  /// No description provided for @reservationUndoPurchase.
  ///
  /// In en, this message translates to:
  /// **'Return to reserved'**
  String get reservationUndoPurchase;

  /// No description provided for @reservationCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel reservation'**
  String get reservationCancel;

  /// No description provided for @reservationCancelConfirm.
  ///
  /// In en, this message translates to:
  /// **'The gift will be available to other family members again.'**
  String get reservationCancelConfirm;

  /// No description provided for @reservationEmpty.
  ///
  /// In en, this message translates to:
  /// **'You haven’t reserved any gifts yet.'**
  String get reservationEmpty;

  /// No description provided for @reservationConflict.
  ///
  /// In en, this message translates to:
  /// **'The reservation has changed. Check the refreshed wishlist.'**
  String get reservationConflict;

  /// No description provided for @catalogSearch.
  ///
  /// In en, this message translates to:
  /// **'Search gifts, products or brands'**
  String get catalogSearch;

  /// No description provided for @catalogCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get catalogCategory;

  /// No description provided for @catalogBrand.
  ///
  /// In en, this message translates to:
  /// **'Brand'**
  String get catalogBrand;

  /// No description provided for @catalogAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get catalogAll;

  /// No description provided for @catalogClear.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get catalogClear;

  /// No description provided for @catalogResetFilters.
  ///
  /// In en, this message translates to:
  /// **'Reset filters'**
  String get catalogResetFilters;

  /// No description provided for @catalogDemo.
  ///
  /// In en, this message translates to:
  /// **'Sample product'**
  String get catalogDemo;

  /// No description provided for @catalogDemoNotice.
  ///
  /// In en, this message translates to:
  /// **'Sample catalog. Live pricing and availability are not connected yet.'**
  String get catalogDemoNotice;

  /// No description provided for @catalogAdd.
  ///
  /// In en, this message translates to:
  /// **'Add to wishlist'**
  String get catalogAdd;

  /// No description provided for @catalogEmpty.
  ///
  /// In en, this message translates to:
  /// **'No products match your search.'**
  String get catalogEmpty;

  /// No description provided for @catalogMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get catalogMore;

  /// No description provided for @catalogAccountRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in to search and save wishes.'**
  String get catalogAccountRequired;

  /// No description provided for @catalogWishSaved.
  ///
  /// In en, this message translates to:
  /// **'Your wish has been saved.'**
  String get catalogWishSaved;

  /// No description provided for @liveElectronics.
  ///
  /// In en, this message translates to:
  /// **'Electronics'**
  String get liveElectronics;

  /// No description provided for @liveFashion.
  ///
  /// In en, this message translates to:
  /// **'Fashion & accessories'**
  String get liveFashion;

  /// No description provided for @liveHome.
  ///
  /// In en, this message translates to:
  /// **'Home & kitchen'**
  String get liveHome;

  /// No description provided for @liveSport.
  ///
  /// In en, this message translates to:
  /// **'Sports & outdoors'**
  String get liveSport;

  /// No description provided for @liveBeauty.
  ///
  /// In en, this message translates to:
  /// **'Beauty'**
  String get liveBeauty;

  /// No description provided for @liveGaming.
  ///
  /// In en, this message translates to:
  /// **'Gaming & entertainment'**
  String get liveGaming;

  /// No description provided for @liveHobbies.
  ///
  /// In en, this message translates to:
  /// **'Hobbies & creativity'**
  String get liveHobbies;

  /// No description provided for @liveBooks.
  ///
  /// In en, this message translates to:
  /// **'Books'**
  String get liveBooks;

  /// No description provided for @liveToys.
  ///
  /// In en, this message translates to:
  /// **'Toys'**
  String get liveToys;

  /// No description provided for @liveGarden.
  ///
  /// In en, this message translates to:
  /// **'Garden & tools'**
  String get liveGarden;

  /// No description provided for @liveAutomotive.
  ///
  /// In en, this message translates to:
  /// **'Automotive'**
  String get liveAutomotive;

  /// No description provided for @liveEnterSearch.
  ///
  /// In en, this message translates to:
  /// **'The search phrase may contain up to 160 characters.'**
  String get liveEnterSearch;

  /// No description provided for @liveBrandOptional.
  ///
  /// In en, this message translates to:
  /// **'Brand (optional)'**
  String get liveBrandOptional;

  /// No description provided for @liveMarket.
  ///
  /// In en, this message translates to:
  /// **'Shopping country'**
  String get liveMarket;

  /// No description provided for @liveCzechia.
  ///
  /// In en, this message translates to:
  /// **'Czechia'**
  String get liveCzechia;

  /// No description provided for @liveSlovakia.
  ///
  /// In en, this message translates to:
  /// **'Slovakia'**
  String get liveSlovakia;

  /// No description provided for @liveGermany.
  ///
  /// In en, this message translates to:
  /// **'Germany'**
  String get liveGermany;

  /// No description provided for @liveUK.
  ///
  /// In en, this message translates to:
  /// **'United Kingdom'**
  String get liveUK;

  /// No description provided for @liveUSA.
  ///
  /// In en, this message translates to:
  /// **'United States'**
  String get liveUSA;

  /// No description provided for @liveSearch.
  ///
  /// In en, this message translates to:
  /// **'Search products'**
  String get liveSearch;

  /// No description provided for @liveLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied.'**
  String get liveLinkCopied;

  /// No description provided for @liveCopyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy offer link'**
  String get liveCopyLink;

  /// No description provided for @liveNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'The search server is not configured yet.'**
  String get liveNotConfigured;

  /// No description provided for @liveLimit.
  ///
  /// In en, this message translates to:
  /// **'Search limit reached. Try again later.'**
  String get liveLimit;

  /// No description provided for @liveBusy.
  ///
  /// In en, this message translates to:
  /// **'A search is already running. Try again shortly.'**
  String get liveBusy;

  /// No description provided for @livePriceNotice.
  ///
  /// In en, this message translates to:
  /// **'Check current pricing and availability with the seller.'**
  String get livePriceNotice;

  /// No description provided for @liveOpenLink.
  ///
  /// In en, this message translates to:
  /// **'Open offer'**
  String get liveOpenLink;

  /// No description provided for @catalogNoFeeds.
  ///
  /// In en, this message translates to:
  /// **'No product feeds have been imported yet. You can add a product from a link.'**
  String get catalogNoFeeds;

  /// No description provided for @catalogImportLink.
  ///
  /// In en, this message translates to:
  /// **'Add a product from a link'**
  String get catalogImportLink;

  /// No description provided for @catalogPreviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load store data. You can complete the wish manually.'**
  String get catalogPreviewFailed;

  /// No description provided for @catalogRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh catalog'**
  String get catalogRefresh;

  /// No description provided for @catalogInStock.
  ///
  /// In en, this message translates to:
  /// **'In stock at seller'**
  String get catalogInStock;

  /// No description provided for @catalogLimitedStock.
  ///
  /// In en, this message translates to:
  /// **'Limited stock'**
  String get catalogLimitedStock;

  /// No description provided for @catalogOutOfStock.
  ///
  /// In en, this message translates to:
  /// **'Out of stock'**
  String get catalogOutOfStock;

  /// No description provided for @catalogPreOrder.
  ///
  /// In en, this message translates to:
  /// **'Pre-order'**
  String get catalogPreOrder;

  /// No description provided for @catalogBackOrder.
  ///
  /// In en, this message translates to:
  /// **'Available to order'**
  String get catalogBackOrder;

  /// No description provided for @catalogOnlineOnly.
  ///
  /// In en, this message translates to:
  /// **'Online only'**
  String get catalogOnlineOnly;

  /// No description provided for @catalogInStoreOnly.
  ///
  /// In en, this message translates to:
  /// **'In-store only'**
  String get catalogInStoreOnly;

  /// No description provided for @catalogDiscontinued.
  ///
  /// In en, this message translates to:
  /// **'Discontinued'**
  String get catalogDiscontinued;

  /// No description provided for @catalogAvailabilityUnknown.
  ///
  /// In en, this message translates to:
  /// **'Availability unknown'**
  String get catalogAvailabilityUnknown;

  /// No description provided for @profileName.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get profileName;

  /// No description provided for @profileBio.
  ///
  /// In en, this message translates to:
  /// **'About me'**
  String get profileBio;

  /// No description provided for @profileChangePhoto.
  ///
  /// In en, this message translates to:
  /// **'Change profile photo'**
  String get profileChangePhoto;

  /// No description provided for @profileRemovePhoto.
  ///
  /// In en, this message translates to:
  /// **'Remove profile photo'**
  String get profileRemovePhoto;

  /// No description provided for @profileSaved.
  ///
  /// In en, this message translates to:
  /// **'Profile saved.'**
  String get profileSaved;

  /// No description provided for @dashboardOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get dashboardOverview;

  /// No description provided for @dashboardPending.
  ///
  /// In en, this message translates to:
  /// **'Awaiting confirmation'**
  String get dashboardPending;

  /// No description provided for @dashboardRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent wishes'**
  String get dashboardRecent;

  /// No description provided for @catalogFilters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get catalogFilters;

  /// No description provided for @catalogRecentSearches.
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get catalogRecentSearches;

  /// No description provided for @catalogClearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get catalogClearHistory;

  /// No description provided for @profileBioVisibility.
  ///
  /// In en, this message translates to:
  /// **'Visible to family members.'**
  String get profileBioVisibility;

  /// No description provided for @catalogSubmit.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get catalogSubmit;

  /// No description provided for @familyManage.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get familyManage;

  /// No description provided for @familyNoOtherMembers.
  ///
  /// In en, this message translates to:
  /// **'Invite your first family member.'**
  String get familyNoOtherMembers;

  /// No description provided for @familyShowMore.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get familyShowMore;

  /// No description provided for @familyShowLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get familyShowLess;

  /// No description provided for @memberViewWishes.
  ///
  /// In en, this message translates to:
  /// **'Wishes'**
  String get memberViewWishes;

  /// No description provided for @memberOpenWishes.
  ///
  /// In en, this message translates to:
  /// **'View wishes'**
  String get memberOpenWishes;

  /// No description provided for @familyCodeFormat.
  ///
  /// In en, this message translates to:
  /// **'Enter 6 letters or digits.'**
  String get familyCodeFormat;

  /// No description provided for @familyRename.
  ///
  /// In en, this message translates to:
  /// **'Rename family'**
  String get familyRename;

  /// No description provided for @familyRevokeInvite.
  ///
  /// In en, this message translates to:
  /// **'Revoke invitation'**
  String get familyRevokeInvite;

  /// No description provided for @familyRevokeConfirm.
  ///
  /// In en, this message translates to:
  /// **'The current code will stop working. Existing family members will not change.'**
  String get familyRevokeConfirm;

  /// No description provided for @familyRemoveMember.
  ///
  /// In en, this message translates to:
  /// **'Remove member'**
  String get familyRemoveMember;

  /// No description provided for @familyRemoveMemberConfirm.
  ///
  /// In en, this message translates to:
  /// **'This member will lose family access. Their own wishes remain private; shared wishes and reservations will be adjusted.'**
  String get familyRemoveMemberConfirm;

  /// No description provided for @familyJoinRateLimit.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again in 15 minutes.'**
  String get familyJoinRateLimit;

  /// No description provided for @familyForbidden.
  ///
  /// In en, this message translates to:
  /// **'Only the family owner can perform this action.'**
  String get familyForbidden;

  /// No description provided for @dashboardGreeting.
  ///
  /// In en, this message translates to:
  /// **'Hi'**
  String get dashboardGreeting;

  /// No description provided for @catalogDetail.
  ///
  /// In en, this message translates to:
  /// **'Product details'**
  String get catalogDetail;

  /// No description provided for @catalogPriceUnknown.
  ///
  /// In en, this message translates to:
  /// **'Price unavailable'**
  String get catalogPriceUnknown;

  /// No description provided for @catalogRelated.
  ///
  /// In en, this message translates to:
  /// **'Similar offers'**
  String get catalogRelated;

  /// No description provided for @catalogRelatedHint.
  ///
  /// In en, this message translates to:
  /// **'Results by product name. Check the exact model and variant before buying.'**
  String get catalogRelatedHint;

  /// No description provided for @catalogFindRelated.
  ///
  /// In en, this message translates to:
  /// **'Find offers'**
  String get catalogFindRelated;

  /// No description provided for @catalogAddShort.
  ///
  /// In en, this message translates to:
  /// **'Add wish'**
  String get catalogAddShort;

  /// No description provided for @wishPrivateHint.
  ///
  /// In en, this message translates to:
  /// **'Only you can see this wish. Select a family to share it.'**
  String get wishPrivateHint;

  /// No description provided for @wishFamilyHint.
  ///
  /// In en, this message translates to:
  /// **'Members of the selected family can see this wish.'**
  String get wishFamilyHint;

  /// No description provided for @profileBirthday.
  ///
  /// In en, this message translates to:
  /// **'Birthday'**
  String get profileBirthday;

  /// No description provided for @profileBirthdayOptional.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get profileBirthdayOptional;

  /// No description provided for @profileBirthdayRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove birthday'**
  String get profileBirthdayRemove;

  /// No description provided for @profileBirthdayHint.
  ///
  /// In en, this message translates to:
  /// **'Your family can see the day and month. We do not store the year.'**
  String get profileBirthdayHint;

  /// No description provided for @profileDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get profileDay;

  /// No description provided for @profileMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get profileMonth;

  /// No description provided for @events.
  ///
  /// In en, this message translates to:
  /// **'Events'**
  String get events;

  /// No description provided for @eventUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming events'**
  String get eventUpcoming;

  /// No description provided for @eventNoUpcoming.
  ///
  /// In en, this message translates to:
  /// **'No upcoming events yet.'**
  String get eventNoUpcoming;

  /// No description provided for @eventCreate.
  ///
  /// In en, this message translates to:
  /// **'Add event'**
  String get eventCreate;

  /// No description provided for @eventEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit event'**
  String get eventEdit;

  /// No description provided for @eventDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete event'**
  String get eventDelete;

  /// No description provided for @eventName.
  ///
  /// In en, this message translates to:
  /// **'Event name'**
  String get eventName;

  /// No description provided for @eventEmpty.
  ///
  /// In en, this message translates to:
  /// **'This family has no custom events yet.'**
  String get eventEmpty;

  /// No description provided for @eventDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'The event will be removed, but its wishes will remain in the family.'**
  String get eventDeleteConfirm;

  /// No description provided for @eventOccasion.
  ///
  /// In en, this message translates to:
  /// **'Occasion'**
  String get eventOccasion;

  /// No description provided for @eventNone.
  ///
  /// In en, this message translates to:
  /// **'No occasion'**
  String get eventNone;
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
