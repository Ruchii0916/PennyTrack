# PennyTrack Android – Royal Navy

මෙය Flutter Android project එකකි. Android APK එකක් build කිරීම සඳහා GitHub Actions workflow එක ඇතුළත් කර ඇත.

## Phone එකෙන් APK එක හදාගන්න

1. GitHub account එකක් සාදා `pennytrack` නමින් අලුත් repository එකක් සාදන්න.
2. මේ ZIP එකේ ඇතුළත files සියල්ල repository එකට upload කරන්න. `.github/workflows/build-apk.yml` ඇතුළත් විය යුතුය.
3. Repository එකේ **Actions** tab එකට යන්න.
4. **Build PennyTrack APK** තෝරා **Run workflow** ඔබන්න.
5. Build එක සාර්ථක වූ පසු workflow run එකේ **Artifacts** යටතේ `PennyTrack-Android-APK` download කරන්න.
6. ZIP එක extract කර `app-release.apk` Android phone එකේ install කරන්න.

## සටහන්

- Transactions, savings, budget සහ upcoming bills දැනට phone එකේ local preferences තුළ save වේ.
- Upcoming expense reminder එක due date එකට පෙර දවසේ උදේ 9ට schedule වේ. Android notification permission අවශ්‍යයි.
- මෙය මුල් MVP එකකි. PIN/biometric lock, encrypted backup, recurring payment automation, editable/deletable bills, report export සහ robust monthly analytics ඉදිරි versions වලට තවම එක් කළ යුතුය.
- Android 13+ devices වල notification permission ඉල්ලා ලබාදිය යුතුය. Battery restrictions නිසා notification timing device එක අනුව වෙනස් විය හැක.
- APK එක build කිරීමට GitHub account එකක් සහ internet connection එකක් අවශ්‍ය වේ.
