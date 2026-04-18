# Night Nest 🌙

An emotional support and baby tracking app for parents of newborns and preemies. Built with Flutter and Firebase.

## Overview

Night Nest is a comprehensive parenting companion app designed to help parents navigate the early days of parenthood with emotional support, community connection, and practical baby tracking tools.

**Live Demo:** https://night-nest-new.web.app

## Features

### 👶 Baby Tracking
- **Sleep Schedule** - Log and track baby's sleep patterns, feeding times, and nappy changes
- **Feed Logging** - Record breast, bottle, formula, and expressed feeding sessions
- **Nappy Changes** - Track wet and bowel changes with timestamps
- **Family Sharing** - Share tracking with your partner using unique family codes

### 💭 Emotional Support
- **Daily Reflections** - Structured reflection and intention setting with mood tracking
- **Journal** - Free-form journaling with mood selection (Happy, Calm, Neutral, Sad, Anxious)
- **Mood Tracker** - Visualize emotional trends over the past 30 days
- **Affirmations** - Time-based affirmations and motivational messages
- **Grounding Techniques** - Interactive mental health tools including:
  - Box Breathing
  - 5-4-3-2-1 Technique
  - Progressive Muscle Relaxation
  - Body Scan
  - Guided Imagery
  - Gentle Movement

### 💬 Community
- **Chat Rooms** - Connect with other parents in themed rooms:
  - NICU Parents
  - Early Days at Home
  - When Care Gets Intensive (hospital/specialized care)
  - The Night Hours
  - Feeding & Nourishment
  - Just Talk (General)
- **Saved Chats** - Save meaningful messages from chat rooms
- **Real-time Messaging** - Live updates with message reactions

### 🎛️ Customization
- **Night Mode** - Dark theme optimized for nighttime use
- **Notifications** - Custom bedtime affirmation reminders
- **Audio Toggle** - Control sound effects
- **Username Profile** - Personalize your identity

## Tech Stack

- **Framework:** Flutter (Web, iOS, Android, macOS)
- **Backend:** Firebase (Authentication, Cloud Firestore, Hosting)
- **State Management:** Flutter StatefulWidget
- **Local Storage:** SharedPreferences
- **Real-time Updates:** Firestore Snapshots & Streams

## Getting Started

### Prerequisites
- Flutter SDK (3.0+)
- Dart SDK
- Firebase account

### Installation

1. **Clone the repository:**
```bash
git clone https://github.com/Niall-ReidNN/night_nest_fresh.git
cd night_nest_fresh
```

2. **Install dependencies:**
```bash
flutter pub get
```

3. **Configure Firebase:**
- Create a Firebase project at https://console.firebase.google.com
- Add your Firebase configuration to `lib/firebase_options.dart`
- Enable Firebase Authentication (Anonymous sign-in)
- Enable Cloud Firestore

4. **Run the app:**

**Web:**
```bash
flutter run -d chrome
```

**iOS:**
```bash
flutter run -d ios
```

**Android:**
```bash
flutter run -d android
```

**macOS:**
```bash
flutter run -d macos
```

## Project Structure

```
lib/
├── main.dart                 # App entry point
├── firebase_options.dart     # Firebase configuration
├── models/
│   ├── family.dart
│   ├── sleep_entry.dart
│   └── nappy_change.dart
├── screens/
│   ├── splash_screen.dart
│   ├── consent_screen.dart
│   ├── main_screen.dart
│   ├── sleep_schedule_screen.dart
│   ├── journal_screen.dart
│   ├── chat_screen.dart
│   ├── settings_screen.dart
│   └── ... (13+ more screens)
└── services/
    └── notification_service.dart

assets/
├── images/
├── audio/
└── legal/
    ├── eula.txt
    ├── privacy_policy.txt
    └── terms_of_service.txt
```

## Key Features Implementation

### Family Code Sharing
Parents can create a unique 6-digit family code to share with their partner. Data syncs in real-time across both devices. When you join a family:
1. Create a 6-digit code
2. Share the code with your partner
3. Partner enters the code to join
4. All sleep, feed, and nappy data is now shared in real-time

### Real-time Data Sync
Sleep schedule and nappy changes automatically sync between family members using Firestore real-time listeners.

### Offline Support
Data is cached locally using SharedPreferences, allowing the app to work offline and sync when connection is restored.

## Firestore Security Rules

The app implements security rules that:
- Allow authenticated users to create family codes
- Prevent unauthorized access to other families' data
- Allow family members to view and edit shared data
- Prevent deletion of family records

## Deployment

### Firebase Hosting (Current)
The app is deployed at: https://night-nest-new.web.app

To deploy updates:
```bash
flutter build web --release
firebase deploy --only hosting --project night-nest-new
```

### Build for Production
```bash
# Web
flutter build web --release

# iOS
flutter build ios --release

# Android
flutter build apk --release

# macOS
flutter build macos --release
```

## Development Roadmap

- [ ] Push notifications for sleep reminders
- [ ] Baby photo gallery
- [ ] Growth tracking (weight, height, milestones)
- [ ] Pediatrician appointment tracker
- [ ] Export data as PDF/CSV
- [ ] Dark mode toggle
- [ ] Multi-language support
- [ ] Offline mode improvements
- [ ] Mobile app deployment (iOS App Store, Google Play)
- [ ] Wearable device integration

## Legal

This app includes the following legal documents:
- EULA (End User License Agreement)
- Privacy Policy
- Terms of Service

All documents are bundled in `assets/legal/` and displayed during onboarding.

## Contributors

This app was built with the assistance of AI (Claude).

## License

This project is proprietary. All rights reserved.

## Support

For issues, feature requests, or feedback, please open an issue on GitHub.

## Acknowledgments

- Built with [Flutter](https://flutter.dev)
- Powered by [Firebase](https://firebase.google.com)
- Beautiful UI inspired by modern parenting apps
- Community-focused design for emotional support

---

**Night Nest** - Supporting parents through every night. 🌙💙

