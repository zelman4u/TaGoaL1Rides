import type {
  OnboardingConfigRecord,
  OnboardingFaqRecord,
  OnboardingLanguage,
  OnboardingStatus,
  OnboardingStepRecord,
  UserOnboardingProgressRecord,
} from '../src/shared/types';
import type { RealtimeHub } from './realtime';
import type { RiderStore } from './store';

export class OnboardingError extends Error {
  constructor(
    message: string,
    public statusCode = 400,
    public code?: string,
  ) {
    super(message);
  }
}

export function createDefaultOnboardingSeed(now: string): {
  onboardingConfig: OnboardingConfigRecord;
  userOnboardingProgress: UserOnboardingProgressRecord[];
} {
  const passengerSteps: OnboardingStepRecord[] = [
    {
      id: 'pax_01_welcome',
      role: 'passenger',
      order: 1,
      category: 'getting_started',
      stepTag: 'STEP 1 OF 13 · WELCOME',
      titleEn: 'Welcome to Tagoloan Rides!',
      titleCeb: 'Maayong Pag-abot sa Tagoloan Rides!',
      descriptionEn:
        'Your local platform for connecting with verified Tagoloan Rush riders for Pasakay, Pasugo, Pasa-Buy, and Pick-Up services. Learn how to post a request, compare available riders, and choose the best rider near your location.',
      descriptionCeb:
        'Ang imong lokal nga app para makakonekta sa beripikado nga Tagoloan Rush riders alang sa Pasakay, Pasugo, Pasa-Buy, ug Pick-Up. Kat-oni unsaon pag-request ug pagpili sa rider nga duol sa imong lokasyon.',
      bulletsEn: [
        'Supports Tagoloan Rush community-choice booking — YOU pick your preferred rider.',
        'Check the live Tagoloan Weather Banner at the top before every trip or errand.',
        'Switch between English and Cebuano anytime using the language button above.',
      ],
      bulletsCeb: [
        'Ikaw mismo ang mopili sa imong gusto nga rider — walay pugos nga auto-assign.',
        'Tan-awa ang live Tagoloan Weather Banner sa ibabaw una molakaw.',
        'Pwede ka magbalhin tali sa English ug Cebuano gamit ang button sa ibabaw.',
      ],
      whereToGo: 'Home Tab (Ride)',
      targetTabIndex: 0,
      iconKey: 'sparkles',
      accentHex: '#2563EB',
      imageAsset: 'assets/images/cartoon_fleet/tagoloan_promo.jpg',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'pax_02_dashboard',
      role: 'passenger',
      order: 2,
      category: 'dashboard',
      stepTag: 'STEP 2 OF 13 · DASHBOARD',
      titleEn: 'Your Passenger Dashboard',
      titleCeb: 'Imong Passenger Dashboard',
      descriptionEn:
        'Everything you need is organized cleanly between the top bar and the floating bottom navigation dock.',
      descriptionCeb:
        'Ang tanan nimong gikinahanglan hapsay nga nakahan-ay sa ibabaw nga bar ug sa floating navigation sa ubos.',
      bulletsEn: [
        'Bottom Tabs: Ride (Rush Board / Pa-Ride / Pa-Sugo), Trips (history), Rewards (tiers & vouchers), Wallet, and Profile.',
        'Top Bar: Private Messenger Inbox, Help & Tutorial Guide, Emergency SOS / Support, Notifications bell, and Dark/Light Theme.',
        'Quick Stat Strip shows your live Wallet balance, Reward Points, and Membership Tier at a glance.',
      ],
      bulletsCeb: [
        'Mga Tab sa Ubos: Ride (Rush Board / Pa-Ride / Pa-Sugo), Trips, Rewards, Wallet, ug Profile.',
        'Top Bar: Messenger Inbox, Help & Guide, Emergency SOS, Notifications, ug Theme.',
        'Makita dayon ang imong Wallet, Points, ug Membership Tier sa home screen.',
      ],
      whereToGo: 'Bottom Dock & Top Bar',
      targetTabIndex: 0,
      iconKey: 'layoutDashboard',
      accentHex: '#0EA5E9',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'pax_03_services',
      role: 'passenger',
      order: 3,
      category: 'services',
      stepTag: 'STEP 3 OF 13 · SERVICES',
      titleEn: 'Understanding Available Services',
      titleCeb: 'Mga Serbisyo nga Magamit',
      descriptionEn:
        'Choose the service that fits your need right from the Rush Board or Quick Service Tiles.',
      descriptionCeb:
        'Pilia ang serbisyo nga imong gikinahanglan direkta sa Rush Board o Service Tiles.',
      bulletsEn: [
        'Pasakay — Request a motorcycle ride from an available rider (e.g. Poblacion to Baluarte).',
        'Pasugo — Send or deliver an item/document to another address in Tagoloan.',
        'Pasa-Buy — Ask a rider to buy food, groceries, or pharmacy items on your behalf (e.g. Jollibee or Rose Pharmacy).',
        'Pick-Up — Have a rider collect an existing parcel or order from a store/person and bring it to you.',
      ],
      bulletsCeb: [
        'Pasakay — Magpahatod sakay sa motor padulong sa imong destinasyon.',
        'Pasugo — Magpadala o magpahatud og butang o dokumento sa laing lugar.',
        'Pasa-Buy — Magpapalit og pagkaon, tambal, o grocery gikan sa tindahan.',
        'Pick-Up — Magpakuha og order o pakete ug ipahatod sa imong adres.',
      ],
      whereToGo: 'Ride Tab → Rush Board',
      targetTabIndex: 0,
      iconKey: 'shoppingBag',
      accentHex: '#10B981',
      imageAsset: 'assets/images/cartoon_fleet/motorela_blue.jpg',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'pax_04_create_request',
      role: 'passenger',
      order: 4,
      category: 'booking',
      stepTag: 'STEP 4 OF 13 · CREATE REQUEST',
      titleEn: 'How to Create a Service Request',
      titleCeb: 'Unsaon Paghimo og Service Request',
      descriptionEn:
        'Tap "Create Service Request" on the Rush Board to publish your need to verified Tagoloan riders.',
      descriptionCeb:
        'I-tap ang "Create Service Request" sa Rush Board aron mapadala ang imong request sa beripikado nga riders.',
      bulletsEn: [
        'Required fields: Service Type, Request Title, Description, Pickup Barangay/Location, and Destination/Delivery Location.',
        'Optional details: Store name, item/purchase list, preferred time, contact preference, and extra notes.',
        'Turn on "Post Anonymously" if you want your name & phone hidden publicly until you pick a rider.',
      ],
      bulletsCeb: [
        'Gikinahanglan: Service Type, Title, Description, Pickup Barangay/Location, ug Destination.',
        'Opsyonal: Ngalan sa tindahan, listahan sa palitonon, oras, ug dugang instruksyon.',
        'I-on ang "Post Anonymously" kung gusto nimo itago ang imong ngalan ug numero sa publiko.',
      ],
      whereToGo: 'Rush Board → Create Service Request',
      targetTabIndex: 0,
      iconKey: 'send',
      accentHex: '#2563EB',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'pax_05_rider_responses',
      role: 'passenger',
      order: 5,
      category: 'booking',
      stepTag: 'STEP 5 OF 13 · RIDER RESPONSES',
      titleEn: 'How Verified Riders Respond',
      titleCeb: 'Unsaon Pagtubag sa mga Rider',
      descriptionEn:
        'Unlike ordinary ride apps, Tagoloan Rush does NOT auto-assign the first rider. Multiple verified riders reply with their current locations so you stay in control.',
      descriptionCeb:
        'Dili awtomatik nga i-assign ang unang motubag. Daghang beripikado nga riders ang motubag sa ilang lokasyon aron ikaw ang makapili.',
      bulletsEn: [
        'Only Admin-verified riders can respond to official requests.',
        'Each reply shows: Rider Name, Official Verification Badge, Reported Barangay & Landmark, Location freshness, ETA note, and message.',
        'Unverified riders are blocked by the system from replying or claiming transactions.',
      ],
      bulletsCeb: [
        'Mga beripikado nga rider lang ang makatubag sa opisyal nga request.',
        'Makita sa matag tubag ang Ngalan, Official Badge, Barangay/Landmark, oras sa lokasyon, ug ETA.',
        'Dili makatubag ang mga wala pa ma-aprobahi sa Admin.',
      ],
      whereToGo: 'Your Request Card → Responding Riders',
      targetTabIndex: 0,
      iconKey: 'users',
      accentHex: '#7C3AED',
      imageAsset: 'assets/images/cartoon_fleet/baobao_yellow.jpg',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'pax_06_choose_rider',
      role: 'passenger',
      order: 6,
      category: 'booking',
      stepTag: 'STEP 6 OF 13 · CHOOSE RIDER',
      titleEn: 'Choosing Your Preferred Rider',
      titleCeb: 'Pagpili sa Imong Gusto nga Rider',
      descriptionEn:
        'Compare all responding riders and pick the one closest to your pickup point, store, or barangay.',
      descriptionCeb:
        'Itandi ang tanang nitubag nga riders ug pilia ang pinakaduol sa imong pickup, tindahan, o barangay.',
      bulletsEn: [
        'Check who is nearest to your store or pickup barangay for faster service.',
        'Look for the green Official Verified Rider indicator and fresh location timestamp.',
        'Tap "Private Chat" first if you want to confirm item prices or pickup landmarks before confirming.',
      ],
      bulletsCeb: [
        'Tan-awa kinsa ang pinakaduol sa tindahan o pickup barangay.',
        'Siguroha ang green nga Official Verified Rider badge ug bag-ong lokasyon.',
        'I-tap ang "Private Chat" kung gusto nimo klarohon ang detalye una i-confirm.',
      ],
      whereToGo: 'Rider Response Card → Private Chat / Choose',
      targetTabIndex: 0,
      iconKey: 'userCheck',
      accentHex: '#10B981',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'pax_07_messenger',
      role: 'passenger',
      order: 7,
      category: 'messenger',
      stepTag: 'STEP 7 OF 13 · MESSENGER',
      titleEn: 'Private Chat & Anonymous Privacy',
      titleCeb: 'Private Chat ug Anonymous Privacy',
      descriptionEn:
        'Use the built-in real-time Messenger (text, emojis, and photos — no voice or video calls) to coordinate safely.',
      descriptionCeb:
        'Gamita ang built-in Messenger (text, emoji, ug litrato lang) aron makig-istorya sa imong rider.',
      bulletsEn: [
        'Send landmark photos, item reference pictures, or quick replies with live read receipts.',
        'For Anonymous requests, riders cannot see your name or start messaging first — YOU initiate private chat with the rider you choose.',
        'Other unselected riders can NEVER read your private conversation.',
      ],
      bulletsCeb: [
        'Makapadala ka og litrato sa landmark o palitonon ug makita ang read receipts.',
        'Sa Anonymous request, ikaw mismo ang mag-una og chat sa imong napili nga rider.',
        'Ang ubang rider dili gayud makakita sa inyong pribadong mensahe.',
      ],
      whereToGo: 'Top Bar → Chat Icon / Private Chat Button',
      targetTabIndex: 0,
      iconKey: 'messageCircle',
      accentHex: '#7C3AED',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'pax_08_confirm_booked',
      role: 'passenger',
      order: 8,
      category: 'booking',
      stepTag: 'STEP 8 OF 13 · BOOKED CONFIRMATION',
      titleEn: 'Confirming a Booking (BOOKED)',
      titleCeb: 'Pag-confirm sa Booking (BOOKED)',
      descriptionEn:
        'Once you agree on details with your chosen rider, tap "Choose & BOOKED" to lock the transaction securely.',
      descriptionCeb:
        'Kung nagkasabot na mo sa detalye, i-tap ang "Choose & BOOKED" aron ma-lock ug makumpirma ang transaksyon.',
      bulletsEn: [
        'The backend records an authenticated BOOKED confirmation and displays a green BOOKED banner on your request.',
        'Other riders are immediately prevented from claiming the same request.',
        'Agreed pricing follows confirmed Tagoloan Rush policies (or stays clearly labeled Pending Admin Confirmation when negotiated directly).',
      ],
      bulletsCeb: [
        'Mo-gawas dayon ang green nga BOOKED confirmation banner sa imong post.',
        'Dili na ma-claim sa ubang rider ang imong request.',
        'Ang presyo mosunod sa kumpirmadong polisiya o sa inyong kasabutan kung pending pa ang taripa.',
      ],
      whereToGo: 'Rider Response → Choose & BOOKED',
      targetTabIndex: 0,
      iconKey: 'badgeCheck',
      accentHex: '#10B981',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'pax_09_tracking',
      role: 'passenger',
      order: 9,
      category: 'location',
      stepTag: 'STEP 9 OF 13 · STATUS & TRACKING',
      titleEn: 'Tracking & Transaction Statuses',
      titleCeb: 'Pag-monitor sa Status sa Transaksyon',
      descriptionEn:
        'Follow real-time progress updates from posting to completion without needing to refresh.',
      descriptionCeb:
        'Sunda ang live status updates gikan sa pag-post hangtod mahuman ang serbisyo.',
      bulletsEn: [
        'Rush Board Statuses: OPEN (awaiting rider replies) → BOOKED (rider locked) → IN PROGRESS → COMPLETED (or CANCELLED).',
        'Pa-Ride Map Bookings also display live route progress on the Tagoloan map when GPS telemetry is active.',
        'If a rider updated their location manually, the badge clearly states MANUAL or STALE rather than pretending live GPS is on.',
      ],
      bulletsCeb: [
        'Status sa Rush Board: OPEN → BOOKED → IN PROGRESS → COMPLETED (o CANCELLED).',
        'Makita sab ang mapa sa Tagoloan para sa mga Pa-Ride ug Pa-Sugo bookings.',
        'Klaro nga nakabutang kung GPS, MANUAL, o STALE ang lokasyon sa rider.',
      ],
      whereToGo: 'Active Request Card & Trips Tab',
      targetTabIndex: 1,
      iconKey: 'mapPin',
      accentHex: '#0EA5E9',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'pax_10_notifications_history',
      role: 'passenger',
      order: 10,
      category: 'dashboard',
      stepTag: 'STEP 10 OF 13 · ALERTS & HISTORY',
      titleEn: 'Notifications, Rewards & History',
      titleCeb: 'Notifications, Rewards ug History',
      descriptionEn:
        'Never miss a rider response, chat message, receipt update, or reward voucher.',
      descriptionCeb:
        'Ayaw palabya ang tubag sa rider, mensahe, resibo, ug mga reward vouchers.',
      bulletsEn: [
        'Tap the Bell icon in the top bar anytime to read booking, rider-reply, and reward notifications.',
        'Open the Trips tab or Rush Board History filter to review past completed and cancelled transactions.',
        'Open the Rewards & Wallet tabs to view earned loyalty points, vouchers, and E-Wallet receipts.',
      ],
      bulletsCeb: [
        'I-tap ang Bell icon sa ibabaw aron mabasa ang tanang alerts ug updates.',
        'Ablihi ang Trips tab o History filter para makita ang nangaging transaksyon.',
        'Tan-awa ang Rewards ug Wallet tabs para sa points, vouchers, ug resibo.',
      ],
      whereToGo: 'Top Bar Bell · Trips · Rewards · Wallet',
      targetTabIndex: 2,
      iconKey: 'bell',
      accentHex: '#F59E0B',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'pax_11_profile_settings',
      role: 'passenger',
      order: 11,
      category: 'dashboard',
      stepTag: 'STEP 11 OF 13 · PROFILE & SETTINGS',
      titleEn: 'Profile, Security & Help Center',
      titleCeb: 'Profile, Seguridad ug Help Center',
      descriptionEn:
        'Keep your account personalized, protected with Email OTP 2FA, and ready for instant bookings.',
      descriptionCeb:
        'I-customize ang imong profile, i-on ang Email OTP 2FA, ug i-save ang paborito nimong mga lugar.',
      bulletsEn: [
        'Upload your clear profile picture and optional Valid ID, and save frequent places (Home / Work).',
        'Enable Email Two-Factor Authentication (2FA) and manage mobile Notification & Location permissions.',
        'Replay this tutorial, launch the Interactive UI Tour, try Practice Mode, or read FAQs anytime from Profile or the top-bar Help button.',
      ],
      bulletsCeb: [
        'Pag-upload og klarong profile photo ug i-save ang imong Home/Work locations.',
        'I-enable ang Email 2FA ug permissions alang sa Notifications ug Location.',
        'Pwede nimo balikon ang Tutorial, UI Tour, Practice Mode, ug FAQ bisan kanus-a sa Profile.',
      ],
      whereToGo: 'Profile Tab',
      targetTabIndex: 4,
      iconKey: 'user',
      accentHex: '#2563EB',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'pax_12_safety',
      role: 'passenger',
      order: 12,
      category: 'safety',
      stepTag: 'STEP 12 OF 13 · SAFETY FIRST',
      titleEn: 'Important Passenger Safety Reminders',
      titleCeb: 'Importante nga Pahimangno sa Seguridad',
      descriptionEn:
        'Stay safe on every Tagoloan ride and errand by following these community safety rules.',
      descriptionCeb:
        'Magpabiling luwas sa matag biyahe ug sugo pinaagi sa pagsunod niining mga lagda.',
      bulletsEn: [
        'Choose ONLY authorized, verified riders displaying the official verification badge.',
        'Always confirm pickup details, item lists, and agreed rates in in-app Messenger before confirming BOOKED.',
        'NEVER share your password or 6-digit Email OTP verification code with anyone.',
        'Use the red SOS / Support button or Report Conversation tool if you see suspicious behavior.',
      ],
      bulletsCeb: [
        'Pilia LANG ang beripikado ug awtorisado nga rider nga naay official verification badge.',
        'Klaroha kanunay ang detalye ug presyo sa in-app chat una i-confirm ang BOOKED.',
        'AYAW gayud ipahibalo ang imong password o 6-digit OTP code sa bisan kinsa.',
        'Gamita ang pula nga SOS / Support button kung adunay kadudahan o emergency.',
      ],
      whereToGo: 'Top Bar → Red SOS / Support Button',
      targetTabIndex: 0,
      iconKey: 'shieldAlert',
      accentHex: '#E11D48',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'pax_13_complete',
      role: 'passenger',
      order: 13,
      category: 'completion',
      stepTag: 'STEP 13 OF 13 · ALL SET!',
      titleEn: "You're Ready to Use Tagoloan Rides!",
      titleCeb: 'Andam na Ka Mogamit sa Tagoloan Rides!',
      descriptionEn:
        'Congratulations! You now know how to post requests, compare verified riders, chat safely, and confirm BOOKED transactions. You can jump straight into your dashboard, take a live UI Tour, or try our safe Practice Mode!',
      descriptionCeb:
        'Pahalipay! Kabalo na ka mag-post og request, mopili og beripikado nga rider, mag-chat nga luwas, ug mag-confirm og BOOKED. Pwede ka na magsugod, mag-UI Tour, o mosulay sa Practice Mode!',
      bulletsEn: [
        'Tap "Start Exploring" to open your Passenger Dashboard immediately.',
        'Want hands-on practice first? Tap "Try Practice Mode" (100% demo — creates zero real bookings).',
        'Need a quick reminder later? Tap the Book icon in the top bar for the Help & Learning Center.',
      ],
      bulletsCeb: [
        'I-tap ang "Start Exploring" aron ablihan dayon ang imong Passenger Dashboard.',
        'Gusto mosulay una? I-tap ang "Try Practice Mode" (demo lang — walay tinuod nga booking).',
        'Bisitaha ang Help & Learning Center bisan kanus-a gamit ang Book icon sa ibabaw.',
      ],
      whereToGo: 'Passenger Dashboard',
      targetTabIndex: 0,
      iconKey: 'rocket',
      accentHex: '#10B981',
      imageAsset: 'assets/images/cartoon_fleet/xrm_red.jpg',
      enabled: true,
      minVersion: 1,
    },
  ];

  const riderSteps: OnboardingStepRecord[] = [
    {
      id: 'rid_01_welcome',
      role: 'rider',
      order: 1,
      category: 'getting_started',
      stepTag: 'STEP 1 OF 14 · WELCOME RIDER',
      titleEn: 'Welcome to the Tagoloan Rider Community!',
      titleCeb: 'Maayong Pag-abot sa Tagoloan Rider Community!',
      descriptionEn:
        'You are part of a trusted local rider network connecting Tagoloan customers with Pasakay, Pasugo, Pasa-Buy, and Pick-Up services. This guide walks you through verification, availability, location updates, responding to requests, and earning safely.',
      descriptionCeb:
        'Parte na ka sa kasaligan nga lokal nga rider network sa Tagoloan alang sa Pasakay, Pasugo, Pasa-Buy, ug Pick-Up. Kini nga giya magtudlo nimo sa beripikasyon, lokasyon, pagtubag sa requests, ug pagpangita.',
      bulletsEn: [
        'Follow each step carefully so you know exactly where to start as a new Rider.',
        'Remember: completing verification in Profile is required before responding to live requests.',
        'Switch between English and Cebuano anytime in the header above.',
      ],
      bulletsCeb: [
        'Sunda ang matag lakang aron kahibalo ka asa magsugod isip bag-ong Rider.',
        'Hinumdumi: kinahanglan ma-aprobahan una ang imong verification sa Profile.',
        'Pwede magbalhin tali sa English ug Cebuano sa ibabaw.',
      ],
      whereToGo: 'Rider Portal',
      targetTabIndex: 4,
      iconKey: 'bike',
      accentHex: '#10B981',
      imageAsset: 'assets/images/cartoon_fleet/barako_black.jpg',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_02_dashboard',
      role: 'rider',
      order: 2,
      category: 'dashboard',
      stepTag: 'STEP 2 OF 14 · RIDER DASHBOARD',
      titleEn: 'Your Rider Cockpit & Navigation',
      titleCeb: 'Imong Rider Dashboard ug Navigation',
      descriptionEn:
        'Your Rider Portal puts every daily tool in one clean mobile-first layout.',
      descriptionCeb:
        'Ang tanan nimong gamit kada adlaw anaa sa usa ka hapsay nga mobile dashboard.',
      bulletsEn: [
        'Bottom Tabs: Dispatch (Rush Board / Pa-Ride / Pa-Sugo), Earnings, Rewards, History, and Profile.',
        'Top Bar: Live Online/Verification status, Messages Inbox, Help & Tutorial Guide, Safety Report, Notifications, and Theme.',
        'Dispatch Mode Tiles let you switch seamlessly between Rush Board requests, direct Pa-Ride dispatches, and Pa-Sugo errands.',
      ],
      bulletsCeb: [
        'Mga Tab sa Ubos: Dispatch (Rush Board / Pa-Ride / Pa-Sugo), Earnings, Rewards, History, ug Profile.',
        'Top Bar: Online/Verification status, Messages, Help Guide, Safety Report, ug Notifications.',
        'Balhin-balhin tali sa Rush Board, Pa-Ride, ug Pa-Sugo sa usa lang ka tap.',
      ],
      whereToGo: 'Dispatch Tab & Bottom Dock',
      targetTabIndex: 0,
      iconKey: 'layoutDashboard',
      accentHex: '#2563EB',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_03_verification',
      role: 'rider',
      order: 3,
      category: 'verification',
      stepTag: 'STEP 3 OF 14 · START HERE (VERIFICATION)',
      titleEn: 'Rider Profile & Official Verification',
      titleCeb: 'Rider Profile ug Opisyal nga Beripikasyon',
      descriptionEn:
        'Creating an account does NOT automatically make you an officially verified rider. Start in Profile to submit your required documents for Administrator review.',
      descriptionCeb:
        'Ang pagrehistro DILI pa awtomatik nga nagpasabot nga beripikado ka na. Sugdi sa Profile aron i-submit ang imong mga dokumento sa Admin.',
      bulletsEn: [
        'Submit your Clear Portrait Photo, Valid Government ID, Driver\'s License, Vehicle Details/OR-CR, and Permit within 4 days.',
        'Only Admin approval grants Official Verified Rider status and the Official Rider Logo — uploading an image yourself never self-verifies your account.',
        'Once Admin validates your clear portrait, it automatically becomes your official Rider profile picture.',
      ],
      bulletsCeb: [
        'I-submit ang Klarong Portrait Photo, Valid ID, Driver\'s License, Vehicle Details/OR-CR sulod sa 4 ka adlaw.',
        'Ang Admin lang ang makahatag sa Official Verified Rider status ug opisyal nga logo.',
        'Kung ma-validate na ang imong klarong litrato, kini mahimong imong opisyal nga Rider photo.',
      ],
      whereToGo: 'Profile Tab → Verification & Documents',
      targetTabIndex: 4,
      iconKey: 'shieldCheck',
      accentHex: '#F59E0B',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_04_availability',
      role: 'rider',
      order: 4,
      category: 'dashboard',
      stepTag: 'STEP 4 OF 14 · AVAILABILITY',
      titleEn: 'Setting Your Availability (Online / Offline)',
      titleCeb: 'Pag-set sa Imong Availability (Online / Offline)',
      descriptionEn:
        'Control when customers and dispatchers can see you as ready to accept rides or errands.',
      descriptionCeb:
        'Kontrola kanus-a ka makita sa mga kustomer nga andam modawat og biyahe o sugo.',
      bulletsEn: [
        'Switch to ONLINE on the Dispatch tab only when you are ready to drive and respond promptly.',
        'Switch to OFFLINE when resting, refueling, or done for the day so you are not shown as available.',
        'Unverified accounts remain temporarily locked from going online until Admin approves your requirements.',
      ],
      bulletsCeb: [
        'I-switch sa ONLINE kung andam ka na modawat ug motubag dayon sa kustomer.',
        'I-OFFLINE kung nagpahuway ka o nahuman na sa biyahe.',
        'Naka-lock pa ang Online switch samtang naghulat sa pag-apruba sa Admin.',
      ],
      whereToGo: 'Dispatch Tab → Online Toggle',
      targetTabIndex: 0,
      iconKey: 'radio',
      accentHex: '#10B981',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_05_location',
      role: 'rider',
      order: 5,
      category: 'location',
      stepTag: 'STEP 5 OF 14 · LOCATION VS TERMINAL',
      titleEn: 'Current Location vs. Official Terminal',
      titleCeb: 'Imong Lokasyon vs. Opisyal nga Terminal',
      descriptionEn:
        'Keep your current location accurate so customers can choose you based on convenience.',
      descriptionCeb:
        'I-update kanunay ang imong lokasyon aron makapili ang mga kustomer base sa kaduol nimo.',
      bulletsEn: [
        'Fixed Official Terminal: An Admin-managed waiting area (never represent a temporary waiting spot as an official terminal).',
        'Current Reported Location: Your live GPS or manually selected Barangay & Landmark (updated anytime from Rush Board).',
        'Public responses display your Barangay & Landmark (not exact raw GPS) plus a freshness timestamp so outdated positions are clearly marked Stale.',
      ],
      bulletsCeb: [
        'Opisyal nga Terminal: Fixed nga lugar nga gi-manage sa Admin (ayaw isulti nga terminal ang temporaryong pahuwayanan).',
        'Current Reported Location: Imong GPS o manual nga Barangay ug Landmark nga dali ra ma-update.',
        'Barangay ug Landmark ang makita sa publiko uban sa oras kung kanus-a gi-update.',
      ],
      whereToGo: 'Rush Board → Update Current Barangay / Landmark',
      targetTabIndex: 0,
      iconKey: 'mapPin',
      accentHex: '#0EA5E9',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_06_incoming_requests',
      role: 'rider',
      order: 6,
      category: 'booking',
      stepTag: 'STEP 6 OF 14 · INCOMING REQUESTS',
      titleEn: 'Reviewing Incoming Customer Requests',
      titleCeb: 'Pagsusi sa Mga Bag-ong Request',
      descriptionEn:
        'Always inspect every request carefully before posting your response.',
      descriptionCeb:
        'Susiha una og maayo ang matag request una ka motubag.',
      bulletsEn: [
        'Check the Service Type (Pasakay, Pasugo, Pasa-Buy, or Pick-Up), pickup barangay, destination, and store/item notes.',
        'Notice whether the post is marked ANONYMOUS — customer details stay hidden until the customer selects you.',
        'Check the Fare Policy status (Confirmed official rate vs Pending Admin Confirmation / agreed with customer).',
      ],
      bulletsCeb: [
        'Tan-awa ang Service Type (Pasakay, Pasugo, Pasa-Buy, Pick-Up), pickup, drop-off, ug mga instruksyon.',
        'Kung ANONYMOUS ang post, pribado ang ngalan sa kustomer hangtod ikaw ang mapili.',
        'Tan-awa sab ang status sa taripa una ka mopadayon.',
      ],
      whereToGo: 'Dispatch → Rush Board → Open Requests',
      targetTabIndex: 0,
      iconKey: 'clipboardList',
      accentHex: '#2563EB',
      imageAsset: 'assets/images/cartoon_fleet/rsx_red.jpg',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_07_responding',
      role: 'rider',
      order: 7,
      category: 'booking',
      stepTag: 'STEP 7 OF 14 · CUSTOMER-CHOICE FLOW',
      titleEn: 'Responding to Customer Requests',
      titleCeb: 'Pagtubag sa Request sa Kustomer',
      descriptionEn:
        'Tagoloan Rush follows the real community customer-choice process — multiple riders may respond, and the customer chooses their preferred rider.',
      descriptionCeb:
        'Gisunod sa Tagoloan Rush ang tinuod nga customer-choice process — daghang rider ang makatubag ug ang kustomer ang mopili.',
      bulletsEn: [
        '1. Review an open request → 2. Tap "Respond with Location" with your current Barangay, Landmark, and ETA.',
        '3. The customer compares all responding riders → 4. The customer chats privately and selects their preferred rider.',
        'Only the selected and confirmed rider owns the booking — never head to a store or pickup before BOOKED confirmation.',
      ],
      bulletsCeb: [
        '1. Susiha ang request → 2. I-tap ang "Respond with Location" uban ang imong Barangay, Landmark, ug ETA.',
        '3. Mopili ang kustomer sa mga nitubag nga riders ug mo-message sa iyang napili.',
        'Ayaw una palit o lakaw kung wala pa makumpirma nga BOOKED kanimo.',
      ],
      whereToGo: 'Open Request → Respond with Location',
      targetTabIndex: 0,
      iconKey: 'send',
      accentHex: '#10B981',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_08_messenger',
      role: 'rider',
      order: 8,
      category: 'messenger',
      stepTag: 'STEP 8 OF 14 · MESSENGER',
      titleEn: 'Customer Messaging & Anonymous Privacy',
      titleCeb: 'Pakig-chat sa Kustomer ug Privacy',
      descriptionEn:
        'Coordinate clearly using real-time text, emojis, and photos in the built-in Messenger (no voice or video calls).',
      descriptionCeb:
        'Gamita ang in-app Messenger (text, emoji, ug litrato lang) aron maklaro ang tanan.',
      bulletsEn: [
        'Reply politely to clarify pickup landmarks, item variants, or estimated store prices.',
        'For Anonymous requests, wait for the customer to initiate private chat — the system protects anonymous customer privacy automatically.',
        'Use photo messages to show store shelves, item alternatives, or arrival landmarks.',
      ],
      bulletsCeb: [
        'Tubag og tarong aron maklaro ang pickup landmark, palitonon, o presyo.',
        'Sa Anonymous posts, hulata ang kustomer nga mag-una og chat kanimo.',
        'Makapadala ka og klarong litrato sa mga palitonon o lokasyon.',
      ],
      whereToGo: 'Top Bar → Messages Inbox / Private Chat',
      targetTabIndex: 0,
      iconKey: 'messageCircle',
      accentHex: '#7C3AED',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_09_booked',
      role: 'rider',
      order: 9,
      category: 'booking',
      stepTag: 'STEP 9 OF 14 · BOOKED LOCK',
      titleEn: 'Confirmed BOOKED Transactions',
      titleCeb: 'Nakumpirma nga BOOKED Transactions',
      descriptionEn:
        'When a customer selects you, the system locks the booking to your account and sends an instant BOOKED notification.',
      descriptionCeb:
        'Kung ikaw ang mapili sa kustomer, ma-lock dayon ang booking kanimo ug makadawat ka og BOOKED alert.',
      bulletsEn: [
        'The request moves to your "Confirmed (BOOKED)" tab and locks out all other riders from claiming it.',
        'Full customer delivery/contact details are now unlocked strictly for you.',
        'Tap "Start Transaction" when you begin and "Mark Completed" once safely delivered or dropped off.',
      ],
      bulletsCeb: [
        'Mobalhin ang request sa imong "Confirmed (BOOKED)" tab ug dili na ma-claim sa uban.',
        'Makita na nimo ang kompleto nga contact ug delivery details sa kustomer.',
        'I-tap ang "Start Transaction" inig sugod ug "Mark Completed" inig kahuman.',
      ],
      whereToGo: 'Rush Board → Confirmed (BOOKED)',
      targetTabIndex: 0,
      iconKey: 'badgeCheck',
      accentHex: '#10B981',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_10_performing_services',
      role: 'rider',
      order: 10,
      category: 'services',
      stepTag: 'STEP 10 OF 14 · PERFORMING SERVICES',
      titleEn: 'Performing Each Service Properly',
      titleCeb: 'Hustong Pagbuhat sa Matag Serbisyo',
      descriptionEn:
        'Follow clear, honest steps for every Tagoloan Rush service you complete.',
      descriptionCeb:
        'Sunda ang klaro ug matinud-anong proseso sa matag serbisyo nga imong dawaton.',
      bulletsEn: [
        'Pasakay: Confirm pickup & destination, drive safely with helmet/road rules, and update trip status.',
        'Pasugo: Verify package instructions, handle items carefully, deliver to exact recipient, and mark completed.',
        'Pasa-Buy: Follow store & item notes; propose substitutes if out of stock (wait for customer approval when required) and record actual purchase receipt where supported.',
        'Pick-Up: Confirm item details at collection point, transport safely, and update status on delivery.',
      ],
      bulletsCeb: [
        'Pasakay: Siguroha ang pickup/drop-off, pag-drive og luwas, ug i-update ang status.',
        'Pasugo: Ampingi ang padala, ihatod sa saktong tawo, ug i-mark completed.',
        'Pasa-Buy: Sunda ang listahan, pangayo og pagtugot kung naay puli, ug ipakita ang tinuod nga resibo.',
        'Pick-Up: I-verify ang kuhaonon nga butang ug ihatod og luwas sa destinasyon.',
      ],
      whereToGo: 'Active Confirmed Transaction Card',
      targetTabIndex: 0,
      iconKey: 'packageCheck',
      accentHex: '#2563EB',
      imageAsset: 'assets/images/cartoon_fleet/motorela_blue.jpg',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_11_earnings_history',
      role: 'rider',
      order: 11,
      category: 'earnings',
      stepTag: 'STEP 11 OF 14 · EARNINGS & HISTORY',
      titleEn: 'Tracking Earnings, History & Awards',
      titleCeb: 'Pagsubay sa Kita, History ug Awards',
      descriptionEn:
        'Review your completed rides, actual earnings vs estimates, and Rider Tier progress anytime.',
      descriptionCeb:
        'Tan-awa ang imong nahuman nga biyahe, tinuod nga kita, ug Rider Tier progress bisan kanus-a.',
      bulletsEn: [
        'Open the Earnings tab for completed trip totals, service fee breakdowns, and cash collected (actuals clearly separated from estimates).',
        'Open the History tab to review all completed and cancelled bookings.',
        'Open Rewards to track Bronze → Platinum Rider status, Monthly Leaderboard rank, and Safety Champion / Rider of the Month badges.',
      ],
      bulletsCeb: [
        'Ablihi ang Earnings tab para makita ang tinuod nga kita ug breakdown sa mga biyahe.',
        'Tan-awa ang History tab para sa nangaging nakumpleto o nakansela nga bookings.',
        'Bisitaha ang Rewards tab para sa imong Rider Tier ug Monthly Leaderboard.',
      ],
      whereToGo: 'Earnings · Rewards · History Tabs',
      targetTabIndex: 1,
      iconKey: 'chartColumn',
      accentHex: '#F59E0B',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_12_notifications_account',
      role: 'rider',
      order: 12,
      category: 'dashboard',
      stepTag: 'STEP 12 OF 14 · ALERTS & ACCOUNT',
      titleEn: 'Notifications, Permissions & Account',
      titleCeb: 'Notifications, Permissions ug Account',
      descriptionEn:
        'Keep alerts and device permissions enabled so you never miss a customer selection or weather warning.',
      descriptionCeb:
        'I-enable ang notifications ug location permissions aron dili ka maulahi sa mga bag-ong request.',
      bulletsEn: [
        'Get instant alerts for new requests, customer selections, BOOKED confirmations, chat messages, and Tagoloan rain/midnight weather advisories.',
        'Manage Email 2FA security, compliance documents, and Gallery/Location permissions in Profile.',
        'Replay this tutorial, launch the Interactive UI Tour, or try Practice Mode anytime from the top-bar Book icon or Profile.',
      ],
      bulletsCeb: [
        'Makadawat ka dayon og alert sa bag-ong request, customer selection, BOOKED, ug weather updates.',
        'I-manage ang imong Email 2FA ug permissions sa Profile tab.',
        'Pwede nimo balikon ang Tutorial, UI Tour, o Practice Mode bisan kanus-a.',
      ],
      whereToGo: 'Top Bar Bell & Profile Tab',
      targetTabIndex: 4,
      iconKey: 'bell',
      accentHex: '#0EA5E9',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_13_safety_conduct',
      role: 'rider',
      order: 13,
      category: 'safety',
      stepTag: 'STEP 13 OF 14 · SAFETY & CONDUCT',
      titleEn: 'Rider Safety & Professional Conduct',
      titleCeb: 'Seguridad sa Dalan ug Maayong Pamatasan',
      descriptionEn:
        'Your reputation builds trust across Tagoloan. Follow these essential professional standards on every trip.',
      descriptionCeb:
        'Ang imong maayong serbisyo nagpalig-on sa pagsalig sa komunidad sa Tagoloan.',
      bulletsEn: [
        'Follow all traffic laws, helmet requirements, and safe speed limits especially during rain or midnight hours.',
        'Respect customers and their property; never share or misuse customer phone numbers or addresses.',
        'Never transact outside verified rules or accept prohibited/illegal items — report suspicious requests via the Safety Report button.',
        'Keep your availability and current barangay/landmark honestly updated.',
      ],
      bulletsCeb: [
        'Sunda ang balaod sa trapiko, pagsuot og helmet, ug pag-amping ilabi na kung ulan o gabii.',
        'Tahora ang kustomer ug ang ilang mga butang; protektahi ang ilang personal nga impormasyon.',
        'Ayaw pagdawat og bawal o ilegal nga butang — i-report dayon sa Safety Report.',
        'I-update og sakto ang imong availability ug lokasyon.',
      ],
      whereToGo: 'Top Bar → Red Safety Shield Icon',
      targetTabIndex: 0,
      iconKey: 'shieldAlert',
      accentHex: '#E11D48',
      enabled: true,
      minVersion: 1,
    },
    {
      id: 'rid_14_complete',
      role: 'rider',
      order: 14,
      category: 'completion',
      stepTag: 'STEP 14 OF 14 · READY TO ROLL!',
      titleEn: "You're Ready to Start Riding with Tagoloan Rides!",
      titleCeb: 'Andam na Ka Mobiyahe sa Tagoloan Rides!',
      descriptionEn:
        'Great job completing the Rider Introduction! Remember: if your verification is still pending, head to Profile first to submit your clear photo & documents. You can also try our zero-risk Practice Mode right now.',
      descriptionCeb:
        'Maayong trabaho! Kung pending pa ang imong beripikasyon, adto una sa Profile aron i-submit ang imong mga dokumento. Pwede sab ka mosulay sa Practice Mode karon dayon.',
      bulletsEn: [
        'Tap "Open Rider Dashboard" (or "Go to Verification" if pending approval) to start right away.',
        'Tap "Try Practice Mode" to rehearse responding, getting chosen, and completing a sample request with zero real data.',
        'Open the Help & Learning Center anytime for FAQs, Rider Guidelines, or Support.',
      ],
      bulletsCeb: [
        'I-tap ang "Open Rider Dashboard" (o "Go to Verification") aron magsugod dayon.',
        'I-tap ang "Try Practice Mode" para makapraktis nga walay tinuod nga booking.',
        'Ablihi ang Help & Learning Center bisan kanus-a para sa FAQ ug suporta.',
      ],
      whereToGo: 'Rider Dashboard / Profile Verification',
      targetTabIndex: 4,
      iconKey: 'rocket',
      accentHex: '#10B981',
      imageAsset: 'assets/images/cartoon_fleet/tagoloan_promo.jpg',
      enabled: true,
      minVersion: 1,
    },
  ];

  const faqs: OnboardingFaqRecord[] = [
    {
      id: 'faq_01_how_booking_works',
      role: 'all',
      category: 'Booking Instructions',
      questionEn: 'How does Tagoloan Rush booking work?',
      answerEn:
        'Customers post a Pasakay, Pasugo, Pasa-Buy, or Pick-Up request. Multiple verified riders respond with their current barangay/landmark. The customer reviews responses, chats privately if needed, chooses their preferred rider, and confirms BOOKED.',
      questionCeb: 'Unsaon pag-book sa Tagoloan Rush?',
      answerCeb:
        'Mag-post ang kustomer og Pasakay, Pasugo, Pasa-Buy, o Pick-Up request. Motubag ang mga beripikadong rider uban ang ilang lokasyon. Ang kustomer ang mopili sa rider ug mo-confirm og BOOKED.',
      enabled: true,
    },
    {
      id: 'faq_02_anonymous',
      role: 'passenger',
      category: 'Privacy & Anonymous Booking',
      questionEn: 'How does Anonymous posting protect my identity?',
      answerEn:
        'When you enable "Post Anonymously", your name, phone number, and photo are hidden publicly. Only after YOU initiate private chat or confirm BOOKED with your chosen rider are your delivery details shared with that rider.',
      questionCeb: 'Giunsa pagprotektar sa Anonymous post ang akong identity?',
      answerCeb:
        'Kung naka-on ang "Post Anonymously", nakatago ang imong ngalan ug numero sa publiko. Ang rider lang nga imong pilion o i-chat ang makakita sa detalye inig kumpirma.',
      enabled: true,
    },
    {
      id: 'faq_03_fares',
      role: 'all',
      category: 'Pricing & Rates',
      questionEn: 'Why does a service say "Fare Policy Pending Admin Confirmation"?',
      answerEn:
        'Tagoloan Rides never publishes unverified or guessed fares as official rates. Until Tagoloan Rush administrators confirm an official rate policy for a service, agree on the fair amount directly with your chosen rider in private chat.',
      questionCeb: 'Nganong nakabutang nga "Pending Admin Confirmation" ang taripa?',
      answerCeb:
        'Dili maghimo-himo og opisyal nga presyo ang app. Samtang wala pa ma-kumpirma sa Admin ang opisyal nga rate, magkasabot lang direkta ang kustomer ug ang napili nga rider sa private chat.',
      enabled: true,
    },
    {
      id: 'faq_04_rider_verify',
      role: 'rider',
      category: 'Rider Verification',
      questionEn: 'Why is my new Rider account locked from responding or going online?',
      answerEn:
        'Registration does not automatically grant official rider status. Upload your Clear Portrait Photo, Valid Government ID, Driver\'s License, and Vehicle details in the Profile tab within 4 days for Administrator review and approval.',
      questionCeb: 'Nganong naka-lock pa ang akong bag-ong Rider account?',
      answerCeb:
        'Kinahanglan una ma-aprobahan sa Admin ang imong Clear Portrait Photo, Valid ID, Driver\'s License, ug detalye sa motor sa Profile tab sulod sa 4 ka adlaw.',
      enabled: true,
    },
    {
      id: 'faq_05_terminal_vs_loc',
      role: 'rider',
      category: 'Location Guide',
      questionEn: 'What is the difference between a Terminal and my Current Location?',
      answerEn:
        'A Terminal is a fixed waiting area verified and managed by Administrators. Your Current Location is where you are right now (updated via GPS or manual Barangay & Landmark). Never mark a temporary waiting spot as an official terminal.',
      questionCeb: 'Unsay kalainan sa Terminal ug sa Current Location?',
      answerCeb:
        'Ang Terminal usa ka fixed nga lugar nga gi-manage sa Admin. Ang Current Location mao ang imong kasamtangang Barangay ug Landmark nga imong gi-update.',
      enabled: true,
    },
    {
      id: 'faq_06_messenger_no_calls',
      role: 'all',
      category: 'Messenger Guide',
      questionEn: 'Can I send photos in Messenger? Are voice or video calls supported?',
      answerEn:
        'Yes! You can send text messages, emojis, emoji reactions, and clear photos (landmarks or item pictures) in real time. Voice calls, video calls, audio messages, and video uploads are intentionally disabled for privacy and speed.',
      questionCeb: 'Makapadala ba og litrato sa Messenger? Naa bay call o video?',
      answerCeb:
        'Oo, makapadala ka og text, emoji, ug klarong litrato. Walay voice call, video call, o audio recording alang sa seguridad ug kapaspas.',
      enabled: true,
    },
  ];

  return {
    onboardingConfig: {
      version: 1,
      enabled: true,
      passengerSteps,
      riderSteps,
      faqs,
      safetyBannerEn:
        'Always verify the Official Rider badge, never share your password or Email OTP, and confirm details inside Tagoloan Rides Messenger.',
      safetyBannerCeb:
        'Siguroha kanunay ang Official Rider badge, ayaw ipahibalo ang imong password o OTP, ug magsabot sulod sa in-app Messenger.',
      updatedAt: now,
    },
    userOnboardingProgress: [],
  };
}

export class OnboardingService {
  constructor(
    private store: RiderStore,
    private hub: RealtimeHub,
  ) {}

  ensureProgressForUser(
    userId: string,
    role: 'passenger' | 'rider',
  ): UserOnboardingProgressRecord {
    const state = this.store.getState();
    const existing = state.userOnboardingProgress.find(
      (p) => p.userId === userId && p.role === role,
    );
    if (existing) return existing;

    const created: UserOnboardingProgressRecord = {
      userId,
      role,
      status: 'not_started',
      completedVersion: 0,
      currentStep: 0,
      completedStepIds: [],
      guidedTourCompleted: false,
      practiceCompleted: false,
      language: 'en',
      updatedAt: new Date().toISOString(),
    };
    state.userOnboardingProgress.push(created);
    this.store.save();
    return created;
  }

  getForUser(userId: string, role: 'passenger' | 'rider') {
    const state = this.store.getState();
    const cfg = state.onboardingConfig;
    const progress = this.ensureProgressForUser(userId, role);

    const allRoleSteps = (role === 'rider' ? cfg.riderSteps : cfg.passengerSteps)
      .filter((s) => s.enabled)
      .sort((a, b) => a.order - b.order);

    // If user already completed an earlier version, surface ONLY newly added steps (minVersion > completedVersion)
    const unseenNewSteps =
      progress.status === 'completed' && cfg.version > progress.completedVersion
        ? allRoleSteps.filter(
            (s) =>
              s.minVersion > progress.completedVersion &&
              !progress.completedStepIds.includes(s.id),
          )
        : [];

    // Should auto-show on first login / unfinished progress / major update with new steps
    const shouldAutoShow =
      cfg.enabled &&
      allRoleSteps.length > 0 &&
      (progress.status === 'not_started' ||
        progress.status === 'in_progress' ||
        unseenNewSteps.length > 0);

    const faqs = cfg.faqs.filter(
      (f) => f.enabled && (f.role === 'all' || f.role === role),
    );

    return {
      enabled: cfg.enabled,
      configVersion: cfg.version,
      shouldAutoShow,
      isUpdateOnly:
        progress.status === 'completed' && unseenNewSteps.length > 0,
      steps: allRoleSteps,
      unseenNewSteps,
      progress,
      faqs,
      safetyBannerEn: cfg.safetyBannerEn,
      safetyBannerCeb: cfg.safetyBannerCeb,
    };
  }

  updateProgress(
    userId: string,
    role: 'passenger' | 'rider',
    body: Record<string, unknown>,
  ): UserOnboardingProgressRecord {
    const progress = this.ensureProgressForUser(userId, role);
    const cfg = this.store.getState().onboardingConfig;

    const validStatuses: OnboardingStatus[] = [
      'not_started',
      'in_progress',
      'completed',
      'skipped',
    ];
    if (validStatuses.includes(body.status as OnboardingStatus)) {
      progress.status = body.status as OnboardingStatus;
    }

    if (typeof body.currentStep === 'number' && Number.isFinite(body.currentStep)) {
      progress.currentStep = Math.max(0, Math.floor(body.currentStep));
    }

    if (Array.isArray(body.completedStepIds)) {
      const merged = new Set(progress.completedStepIds);
      for (const id of body.completedStepIds) {
        if (typeof id === 'string' && id.trim()) merged.add(id.trim());
      }
      progress.completedStepIds = [...merged];
    }

    if (progress.status === 'completed') {
      const roleSteps = (role === 'rider' ? cfg.riderSteps : cfg.passengerSteps)
        .filter((s) => s.enabled)
        .map((s) => s.id);
      progress.completedStepIds = [...new Set([...progress.completedStepIds, ...roleSteps])];
      progress.completedVersion = Math.max(progress.completedVersion, cfg.version);
    } else if (progress.status === 'skipped') {
      progress.completedVersion = Math.max(progress.completedVersion, cfg.version);
    }

    if (typeof body.guidedTourCompleted === 'boolean') {
      progress.guidedTourCompleted = body.guidedTourCompleted;
    }
    if (typeof body.practiceCompleted === 'boolean') {
      progress.practiceCompleted = body.practiceCompleted;
    }
    if (body.language === 'en' || body.language === 'ceb') {
      progress.language = body.language as OnboardingLanguage;
    }

    progress.updatedAt = new Date().toISOString();
    this.store.save();
    return progress;
  }

  resetProgress(userId: string, role: 'passenger' | 'rider'): UserOnboardingProgressRecord {
    const progress = this.ensureProgressForUser(userId, role);
    progress.status = 'not_started';
    progress.currentStep = 0;
    progress.updatedAt = new Date().toISOString();
    this.store.save();
    return progress;
  }

  adminGetConfig() {
    const state = this.store.getState();
    const cfg = state.onboardingConfig;
    const records = state.userOnboardingProgress;
    return {
      config: cfg,
      analytics: {
        totalTrackedUsers: records.length,
        completedCount: records.filter((r) => r.status === 'completed').length,
        inProgressCount: records.filter((r) => r.status === 'in_progress').length,
        skippedCount: records.filter((r) => r.status === 'skipped').length,
        notStartedCount: records.filter((r) => r.status === 'not_started').length,
        guidedTourCompletedCount: records.filter((r) => r.guidedTourCompleted).length,
        practiceCompletedCount: records.filter((r) => r.practiceCompleted).length,
      },
    };
  }

  adminUpdateConfig(
    adminId: string,
    body: Record<string, unknown>,
  ): OnboardingConfigRecord {
    const admin = this.store.findUserById(adminId);
    const cfg = this.store.getState().onboardingConfig;

    if (typeof body.enabled === 'boolean') {
      cfg.enabled = body.enabled;
    }
    if (body.bumpVersion === true) {
      cfg.version += 1;
    } else if (
      typeof body.version === 'number' &&
      Number.isInteger(body.version) &&
      body.version >= cfg.version
    ) {
      cfg.version = body.version;
    }

    if (typeof body.safetyBannerEn === 'string' && body.safetyBannerEn.trim()) {
      cfg.safetyBannerEn = body.safetyBannerEn.trim();
    }
    if (typeof body.safetyBannerCeb === 'string' && body.safetyBannerCeb.trim()) {
      cfg.safetyBannerCeb = body.safetyBannerCeb.trim();
    }

    const sanitizeSteps = (
      raw: unknown,
      role: 'passenger' | 'rider',
      fallback: OnboardingStepRecord[],
    ): OnboardingStepRecord[] => {
      if (!Array.isArray(raw)) return fallback;
      const out: OnboardingStepRecord[] = [];
      for (let i = 0; i < raw.length; i++) {
        const s = raw[i];
        if (!s || typeof s !== 'object') continue;
        const m = s as Record<string, unknown>;
        const titleEn = String(m.titleEn ?? '').trim();
        const descriptionEn = String(m.descriptionEn ?? '').trim();
        if (!titleEn || !descriptionEn) continue;
        out.push({
          id: String(m.id ?? `${role}_step_${i + 1}`).trim(),
          role,
          order: typeof m.order === 'number' ? m.order : i + 1,
          category: (m.category as OnboardingStepRecord['category']) ?? 'getting_started',
          stepTag: String(m.stepTag ?? `STEP ${i + 1}`).trim(),
          titleEn,
          titleCeb: String(m.titleCeb ?? titleEn).trim() || titleEn,
          descriptionEn,
          descriptionCeb:
            String(m.descriptionCeb ?? descriptionEn).trim() || descriptionEn,
          bulletsEn: Array.isArray(m.bulletsEn)
            ? m.bulletsEn.map((b) => String(b).trim()).filter(Boolean)
            : [],
          bulletsCeb: Array.isArray(m.bulletsCeb)
            ? m.bulletsCeb.map((b) => String(b).trim()).filter(Boolean)
            : [],
          whereToGo: String(m.whereToGo ?? 'Dashboard').trim(),
          targetTabIndex:
            typeof m.targetTabIndex === 'number' ? m.targetTabIndex : 0,
          iconKey: String(m.iconKey ?? 'sparkles').trim(),
          accentHex: String(m.accentHex ?? '#2563EB').trim(),
          imageAsset:
            typeof m.imageAsset === 'string' && m.imageAsset.trim()
              ? m.imageAsset.trim()
              : null,
          enabled: m.enabled !== false,
          minVersion:
            typeof m.minVersion === 'number' && m.minVersion >= 1
              ? Math.floor(m.minVersion)
              : 1,
        });
      }
      return out.length > 0 ? out.sort((a, b) => a.order - b.order) : fallback;
    };

    if (body.passengerSteps !== undefined) {
      cfg.passengerSteps = sanitizeSteps(
        body.passengerSteps,
        'passenger',
        cfg.passengerSteps,
      );
    }
    if (body.riderSteps !== undefined) {
      cfg.riderSteps = sanitizeSteps(body.riderSteps, 'rider', cfg.riderSteps);
    }
    if (Array.isArray(body.faqs)) {
      cfg.faqs = body.faqs
        .filter((f): f is Record<string, unknown> => Boolean(f && typeof f === 'object'))
        .map((f, idx) => ({
          id: String(f.id ?? `faq_${idx + 1}`),
          role: ['all', 'passenger', 'rider'].includes(String(f.role))
            ? (f.role as OnboardingFaqRecord['role'])
            : 'all',
          category: String(f.category ?? 'General').trim(),
          questionEn: String(f.questionEn ?? '').trim(),
          answerEn: String(f.answerEn ?? '').trim(),
          questionCeb: String(f.questionCeb ?? f.questionEn ?? '').trim(),
          answerCeb: String(f.answerCeb ?? f.answerEn ?? '').trim(),
          enabled: f.enabled !== false,
        }))
        .filter((f) => f.questionEn.length > 0 && f.answerEn.length > 0);
    }

    cfg.updatedBy = admin?.fullName ?? adminId;
    cfg.updatedAt = new Date().toISOString();

    this.store.addAuditLog({
      actorId: adminId,
      actorName: admin?.fullName ?? 'Admin',
      actorRole: 'admin',
      action: 'ONBOARDING_CONFIG_UPDATED',
      targetType: 'onboarding',
      targetId: `v${cfg.version}`,
      details: `Updated onboarding config (version=${cfg.version}, enabled=${cfg.enabled}, paxSteps=${cfg.passengerSteps.length}, riderSteps=${cfg.riderSteps.length})`,
    });
    this.store.save();
    this.hub.broadcastAll('config:updated', { scope: 'onboarding', version: cfg.version });
    return cfg;
  }
}
