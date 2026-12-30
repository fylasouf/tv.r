set -e
flutter create --platforms=android --org com.example --project-name tvremote app
cp pubspec.yaml app/
cp -r lib assets app/
rm -rf app/test
cp android/MainActivity.kt app/android/app/src/main/kotlin/com/example/tvremote/
sed -i 's|<application|<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.TRANSMIT_IR"/>\n    <application|' app/android/app/src/main/AndroidManifest.xml
cd app && flutter build apk --release
