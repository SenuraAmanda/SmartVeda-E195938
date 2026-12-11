# SmartVeda — ringing medicine alarms and doctor medicine reports
This is a consolidated Android Flutter source project, not just an update. Android project files were recovered from the available RAR; the RAR is truncated before its lib folder, so the Dart base is reconstructed from the previously supplied SmartVeda staged source ZIP and latest authentication/alarm update. No laptop-specific SDK paths, account credentials, build caches or personal data are included.

## 1. Database
- Open the existing SmartVeda Supabase project. Back up records and use a test project with fictional data.
- If the original tables already exist and match the original schema, run database/medicine_alarm_doctor.sql in SQL Editor.
- For a new project run database/full_setup.sql (both schema and migration).
- Configure Email provider, Confirm email, custom SMTP and the two HTML templates in database/. Email delivery must work on the server; this source cannot fix a server SMTP error.
- Edit lib/config.dart: supply your project URL and public publishable key (or legacy anon key). Do not use the database password, secret/service_role key or SMTP credentials in the app.

## 2. Open and build the whole project
1. Extract the ZIP to C:\\Projects\\SmartVeda_Full_Project, or any writable folder. Keep your old project as a backup.
2. In Android Studio use Open and select the extracted project root containing pubspec.yaml.
3. Use your installed Flutter SDK, JDK 17, Android SDK 36 or higher. The Android wrapper is included; machine-specific local.properties is intentionally omitted and Flutter generates it. Gradle/AGP/Kotlin versions are retained from the Android archive. Gradle heap reduced to 3 GB for a laptop.
4. Run from the project root:
    flutter doctor -v
    flutter pub get
    flutter analyze
    flutter test
    flutter run
5. For a local release APK after testing: flutter build apk --release
   Output: build/app/outputs/flutter-apk/app-release.apk.
   The template release signing config uses debug signing for local coursework testing, not production distribution.
If you need to keep your existing Git history, copy the source/configuration changes into the existing repository, review git diff and do not overwrite .git. Commit only tested changes.

## 3. Alarm test on a physical Android phone
- Sign in as patient; open Medicine, add fictional medicine and select a time 2-3 minutes ahead.
- Tap Enable / refresh alarms. Grant notification and Alarms & reminders access. On Android 14+, open Settings > Apps > Special app access > Full screen notifications/intents and allow SmartVeda if offered. For Realme, search for Alarms & reminders and full-screen notifications if the wording differs. Enable auto-start/background activity if your device requires it.
- Check alarm volume in system settings. Lock the screen and verify real ringing. The default device alarm ringtone loops until stopped, with vibration. There is an Android alarm notification for stop/snooze; the Flutter response screen appears when the app opens while ringing. Full-screen display over the lock screen is device/permission dependent.
- Taken and Skipped save a patient-reported response on the device first; Snooze reschedules for 10 minutes. Stop sound alone leaves the status unconfirmed. Test both with internet and with airplane mode, then reconnect and reopen/pull refresh to sync. Do not confuse no response with a confirmed skipped dose.
- Alarms are scheduled for 7 calendar days ahead, one per medicine per day; reopen regularly to extend. Do not rely on this prototype as the sole medication reminder. Force-stop, permission changes, battery restrictions, reboot/device settings and OS behaviour can disrupt alarms. The report tracks planned doses, not proof an alarm rang or that medicine was swallowed.
- Historical dose_logs from the previous app are not migrated into the new medicine_doses table; no historical data is invented. Past dose history is retained when medicine schedule is edited/deleted.

## 4. Doctor test
- Create a separate test account (using your existing working sign-up). In Supabase Authentication > Users copy its UUID. Verify identity before granting an actual doctor role; for coursework use a test account.
- In SQL Editor run, replacing the placeholder:
    insert into public.approved_doctors(user_id)
    values ('DOCTOR_USER_UUID') on conflict do nothing;
- Sign in as that account again. Doctor dashboard appears automatically, with a copyable doctor ID.
- In the patient account: Medicine > Share with doctor > paste the doctor ID > Grant report access > confirm.
- Record medicine status as patient. Sign in as doctor, refresh, open the patient and view Today / 7 days / 30 days. Report is read-only.
- Test a different unlinked account, which must not be able to read patient reports. Revoke patient sharing and refresh the doctor screen; access should be denied/empty. Use the SQL/RLS checks and real accounts to verify. Cached screen data may remain visible until refresh; previously copied data cannot be revoked.

## 5. Scope and testing
This is an uncompiled coursework prototype. No Flutter SDK or Supabase test environment is available here. Verify plugin dependencies, alarm delivery, RLS and all application features before committing or submitting. Other health screens use the earlier integration source (steps sensor, manual vitals, appointments and profile). The offline response queue uses SharedPreferences (not encrypted medical storage); do not use real patient data in this prototype. Offline report browsing and full database offline CRUD are not implemented; offline alarm responses are queued and synced on reopen/refresh. There is no PDF export. No automatic actual missed-dose inference. Doctor identity is approved manually by the database administrator.
Use meaningful Git commits only after you understand and test the actual changes, and declare AI assistance as required by your assignment.
