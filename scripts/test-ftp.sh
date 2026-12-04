#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/test-support.sh ftp
# Trust the disposable fixture CA only in this test binary.
cat > "$fixture_root/trust.h" <<'HEADER'
#include <curl/curl.h>
#include <stdlib.h>
static CURLcode fixturePerform(CURL *handle) {
    const char *ca = getenv("FTP_TEST_CA");
    if (ca && curl_easy_setopt(handle, CURLOPT_CAINFO, ca) != CURLE_OK)
        return CURLE_SSL_CACERT_BADFILE;
    return curl_easy_perform(handle);
}
#define curl_easy_perform fixturePerform
HEADER
xcrun clang -fobjc-arc -include "$fixture_root/trust.h" -c Farcast/Native/FTP/FTPTransport.m -o "$fixture_root/ftp.o"
compile_native_adapter "$fixture_root/ssh.o" "${ssh_sources[@]}"
xcrun swiftc -parse-as-library -import-objc-header Farcast/Native-Bridge.h \
    Farcast/Domain/FileTransferSettings.swift Farcast/Features/Sessions/{RsyncDiscovery,SFTPController}.swift \
    Farcast/Native/FTP/FTPClient.swift Tests/Integration/FTP/roundtrip.swift \
    "$fixture_root/ftp.o" "$fixture_root/ssh.o" -lcurl -L Vendor/Native/lib -lssh2 \
    -Xlinker -rpath -Xlinker "$PWD/Vendor/Native/lib" -o "$fixture_root/client"
export GOCACHE="$PWD/.dependencies/go/build" GOMODCACHE="$PWD/.dependencies/go/modules"
export FARCAST_WG_HELPER="$PWD/Vendor/Native/bin/FarcastWireGuard" FARCAST_FTP_CLIENT="$fixture_root/client"
cd Networking/VPN
go test -count=1 -timeout=150s -run '^TestFTP$' -v .
