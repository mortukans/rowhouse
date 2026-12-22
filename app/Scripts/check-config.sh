#!/bin/sh
# Runs as a build phase. Stops a Release build (Archive) that still has placeholders or test ads in it.
# Usage: check-config.sh <Config.plist> <Info.plist>. CONFIGURATION is set by Xcode.
config="$1"
info="$2"
[ "$CONFIGURATION" = "Release" ] || exit 0
status=0
for file in "$config" "$info"; do
  if [ ! -f "$file" ]; then echo "error: $file not found"; status=1; fi
done
[ $status -eq 0 ] || exit $status
# TestFlight builds (ALLOW_TEST_ADS=YES) may still have placeholders: warn instead of stop.
fail() { if [ "$ALLOW_TEST_ADS" = "YES" ]; then echo "warning: $1"; else echo "error: $1"; status=1; fi; }
values() { sed -e 's/<!--.*-->//' "$1"; }
if values "$config" | grep -q "<string>REPLACE_ME"; then
  fail "Config.plist still has REPLACE_ME values"
fi
if values "$config" | grep -q "com.example"; then
  echo "error: ProductPrefix in Config.plist is still com.example.*"; status=1
fi
force=$(values "$config" | tr -d '\n\t ' | grep -c "<key>ForceTestAds</key><true/>")
if [ "$force" != "0" ]; then
  if [ "$ALLOW_TEST_ADS" = "YES" ]; then
    echo "warning: this build shows TEST ads. Fine for TestFlight, not for the App Store."
  else
    echo "error: ForceTestAds is on. Set it to false, or set ALLOW_TEST_ADS=YES for a TestFlight build."; status=1
  fi
fi
if values "$config" | grep -q "3940256099942544"; then
  fail "a Google test ID is in Config.plist"
fi
if values "$info" | grep -q "3940256099942544"; then
  fail "GADApplicationIdentifier is still Google's test app ID"
fi
exit $status
