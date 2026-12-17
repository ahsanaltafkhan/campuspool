# Release build using the D: toolchain locations (works even in shells that
# started before the environment variables were changed).
$env:GRADLE_USER_HOME = 'D:\DevCache\gradle'
$env:PUB_CACHE = 'D:\DevCache\pub'
$env:ANDROID_HOME = 'D:\Android\Sdk'
$env:ANDROID_SDK_ROOT = 'D:\Android\Sdk'
$defines = @()
if (Test-Path .env) { $defines = @('--dart-define-from-file=.env') }
flutter build apk --release @defines
'BUILD_EXIT=' + $LASTEXITCODE
