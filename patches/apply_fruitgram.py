"""Applies Fruitgram changes to a Telegram-iOS checkout.

Usage: python3 apply_fruitgram.py /path/to/telegram-ios
"""
import json
import os
import re
import shutil
import sys
from pathlib import Path

import features_core
import features_ui

APP_NAME = "Fruitgram"

root = Path(sys.argv[1])
REPO = Path(__file__).resolve().parent.parent


def edit(relative, *changes):
    """Replaces exact pieces of a source file; stops the build when a piece is
    missing, so a Telegram update can never silently drop a fix."""
    path = root / relative
    text = path.read_text(encoding="utf-8")
    for old, new, count in changes:
        # Empty lines of the app often hold spaces, they do not matter here.
        lines = old.split("\n")
        pattern = "\n".join(re.escape(line) if line.strip() or index in (0, len(lines) - 1) else r"[ \t]*"
                            for index, line in enumerate(lines))
        text, found = re.subn(pattern, lambda _: new, text)
        if found != count:
            sys.exit(f"{relative}: expected {count} of {old[:70]!r}, found {found}")
    path.write_text(text, encoding="utf-8")
    print(f"{relative}: {len(changes)} change(s)")


def write_configuration():
    source = root / "build-system" / "appstore-configuration.json"
    config = json.loads(source.read_text(encoding="utf-8"))
    # This repository is public, so the build never sees the real API key.
    # tools/add_key.py puts it into the finished app on the owner's computer.
    config["api_id"] = "9999999"
    config["api_hash"] = "0" * 32
    # Paid Apple permissions. Without them iOS stops the app on the first call,
    # and sideloaded apps (AltStore, LiveContainer) never have them.
    config["enable_siri"] = False
    config["enable_icloud"] = False
    # bundle_id / team_id must match the fake codesigning profiles; the final
    # id is set in tools/package_ipa.py.
    target = root / "build-system" / "fruitgram-configuration.json"
    target.write_text(json.dumps(config, indent=2), encoding="utf-8")
    print("configuration written:", target.name, "(no API key, no iCloud, no Siri)")


def rename_app():
    changed = 0
    pattern = re.compile(
        r"(<key>CFBundleDisplayName</key>\s*<string>)Telegram(</string>)")
    for path in [root / "Telegram" / "BUILD"]:
        if not path.exists():
            continue
        text = path.read_text(encoding="utf-8")
        new, count = pattern.subn(r"\g<1>" + APP_NAME + r"\g<2>", text)
        if count:
            path.write_text(new, encoding="utf-8")
            print(f"{path.relative_to(root)}: {count} display name(s)")
            changed += count

    strings = re.compile(r'("CFBundleDisplayName"\s*=\s*")Telegram(";)')
    for path in (root / "Telegram").rglob("InfoPlist.strings"):
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            text = path.read_text(encoding="utf-16")
        new, count = strings.subn(r"\g<1>" + APP_NAME + r"\g<2>", text)
        if count:
            path.write_text(new, encoding="utf-8")
            changed += count
    # Permission dialogs ("Telegram needs access to...") and the bundle name.
    build = root / "Telegram" / "BUILD"
    text = build.read_text(encoding="utf-8")
    usage = re.compile(r"(<key>NS\w+UsageDescription</key>\s*<string>)([^<]*)(</string>)")
    text = usage.sub(lambda m: m.group(1) + m.group(2).replace("Telegram", APP_NAME) + m.group(3), text)
    text = re.sub(r"(<key>CFBundleName</key>\s*<string>)Telegram(</string>)",
                  r"\g<1>" + APP_NAME + r"\g<2>", text)
    build.write_text(text, encoding="utf-8")
    for path in (root / "Telegram").rglob("InfoPlist.strings"):
        lines = path.read_text(encoding="utf-8").split("\n")
        for index, line in enumerate(lines):
            if "UsageDescription" in line and "=" in line:
                key, value = line.split("=", 1)
                lines[index] = key + "=" + value.replace("Telegram", APP_NAME)
        path.write_text("\n".join(lines), encoding="utf-8")
    print("display name replacements:", changed)
    if not changed:
        # Show where the name lives so the next version can patch it.
        for path in [root / "Telegram" / "BUILD"]:
            if path.exists():
                for number, line in enumerate(
                        path.read_text(encoding="utf-8").splitlines(), 1):
                    if "CFBundleDisplayName" in line or "CFBundleName" in line:
                        print(f"  {path.name}:{number}: {line.strip()}")


def skip_profile_expiration_check():
    """The fake codesigning profiles are expired; Sideloadly re-signs the
    app anyway, so turn the rules_apple expiration error into a message."""
    patched = 0
    for path in root.rglob("plisttool.py"):
        text = path.read_text(encoding="utf-8")
        if "PROFILE_HAS_EXPIRED" not in text:
            continue
        new, count = re.subn(
            r"raise\s+PlistToolError\(\s*(ENTITLEMENTS_PROFILE_HAS_EXPIRED)",
            r"print(\1",
            text)
        if not count:
            for number, line in enumerate(text.splitlines(), 1):
                if "EXPIRED" in line or "in the past" in line:
                    print(f"  {path.relative_to(root)}:{number}: {line.strip()}")
            continue
        path.write_text(new, encoding="utf-8")
        print(f"{path.relative_to(root)}: expiration check off ({count})")
        patched += count
    if not patched:
        sys.exit("plisttool.py expiration check not found")


def use_x86_64_tools():
    """Some prebuilt tools are downloaded for arm64 Macs only. On Intel
    runners switch them to their x86_64 builds (with a fresh checksum)."""
    import hashlib
    import platform
    import urllib.request
    if platform.machine() != "x86_64":
        return
    module = root / "MODULE.bazel"
    text = module.read_text(encoding="utf-8")
    pattern = re.compile(
        r'(name = "wasi_sdk_macos",\s*urls = \[")([^"]+)("\],\s*sha256 = ")'
        r'([0-9a-f]+)("\,\s*strip_prefix = ")([^"]+)(")')
    match = pattern.search(text)
    if not match:
        print("wasi_sdk_macos not found, skipping")
        return
    url = match.group(2).replace("-arm64-macos", "-x86_64-macos")
    prefix = match.group(6).replace("-arm64-macos", "-x86_64-macos")
    data = urllib.request.urlopen(url).read()
    sha = hashlib.sha256(data).hexdigest()
    text = (text[:match.start()]
            + match.group(1) + url + match.group(3) + sha + match.group(5)
            + prefix + match.group(7)
            + text[match.end():])
    module.write_text(text, encoding="utf-8")
    print("wasi_sdk_macos ->", url)


def remove_ios27_api_uses():
    """Telegram-iOS 13.0.1 already calls one iOS 27.1 API that the
    Xcode 26.6 SDK does not have (fold area on multi-display devices)."""
    path = root / "submodules" / "Display" / "Source" / "WindowContent.swift"
    text = path.read_text(encoding="utf-8")
    old = ("return self.eventView.reservedRegions(kind: .division)"
           ".first(where: \\.isActive)?.frame")
    if old in text:
        path.write_text(text.replace(old, "return nil"), encoding="utf-8")
        print("WindowContent.swift: iOS 27.1 reservedRegions removed")


def limit_build_load():
    """Free runners have 4 cores / 14 GB: with full parallelism the Swift
    compiler starves the runner and it loses connection. Build gentler."""
    bazelrc = root / ".bazelrc"
    extra = (
        "\n# Fruitgram: free GitHub runner limits\n"
        "build --jobs=3\n"
        "build --local_resources=memory=HOST_RAM*.6\n"
        "build --local_resources=cpu=HOST_CPUS-1\n"
        "build --worker_max_instances=SwiftCompile=2\n"
        # Sideloaded apps cannot use extensions: a free Apple ID allows 10 app
        # ids a week (each extension takes one), LiveContainer has none at all.
        "build --//Telegram:disableExtensions\n"
    )
    bazelrc.write_text(
        bazelrc.read_text(encoding="utf-8") + extra, encoding="utf-8")
    print(".bazelrc: build load limited")


def launch_without_apple_permissions():
    """Everything the app needs to start in AltStore, SideStore, Sideloadly,
    LiveContainer and with any other signature."""
    # Entry point with a crash report the user can read on the phone.
    main = Path(__file__).with_name("main.m").read_text(encoding="utf-8")
    (root / "Telegram" / "Telegram-iOS" / "main.m").write_text(main, encoding="utf-8")
    print("main.m: crash report added")

    edit("submodules/TelegramUI/Sources/AppDelegate.swift",
         ("private let handleVoipNotifications = false\n",
          "private let handleVoipNotifications = false\n" + APP_DELEGATE_HELPERS, 1),
         ("let maybeAppGroupUrl = FileManager.default.containerURL("
          "forSecurityApplicationGroupIdentifier: appGroupName)",
          "let maybeAppGroupUrl = fruitgramDataUrl(appGroupName: appGroupName)", 1),
         # The app used to read its own signature and send the name from the
         # certificate (for a sideloaded app: the user's Apple ID) to the server.
         ("let signatureDict = BuildConfigExtra.signatureDict()",
          "let signatureDict: [AnyHashable: Any] = [:]", 1),
         ("""}, requestSiriAuthorization: { completion in
            if #available(iOS 10, *) {""",
          """}, requestSiriAuthorization: { completion in
            if !buildConfig.isSiriEnabled {
                completion(false)
            } else if #available(iOS 10, *) {""", 1),
         # Only app extensions need a shared container for uploads.
         ("        configuration.sharedContainerIdentifier = appGroupName\n", "", 1),
         ("""        let baseAppBundleId = Bundle.main.bundleIdentifier!
        let appGroupName = "group.\\(baseAppBundleId)"

        let configuration = URLSessionConfiguration""",
          """        let configuration = URLSessionConfiguration""", 1),
         ("""        if #available(iOS 13.0, *) {
            let cleanupTaskId = "\\(baseAppBundleId).cleanup"
""",
          """        if #available(iOS 13.0, *), fruitgramCanUseBackgroundTask("\\(baseAppBundleId).cleanup") {
            let cleanupTaskId = "\\(baseAppBundleId).cleanup"
""", 1))

    guard_task = """
        guard fruitgramCanUseBackgroundTask(uploadTaskId) else {
            return
        }
"""
    message = 'let uploadTaskId = "\\(baseAppBundleId).upload.message\\(self.nextBackgroundProcessingTaskId)"\n'
    story = 'let uploadTaskId = "\\(baseAppBundleId).upload.story\\(self.nextBackgroundStoryProcessingTaskId)"\n'
    edit("submodules/TelegramUI/Sources/SharedWakeupManager.swift",
         (message, message + guard_task.lstrip("\n"), 1),
         (story, story + guard_task.lstrip("\n"), 1))

    # iCloud key-value storage needs a paid permission too.
    edit("submodules/TelegramCore/Sources/Authorization.swift",
         ("        NSUbiquitousKeyValueStore.default.synchronize()\n", "", 1),
         ("NSUbiquitousKeyValueStore.default", "UserDefaults.standard", 3))

    # The passcode lives in a keychain group that some signatures do not have.
    edit("submodules/PasscodeCore/Sources/Passcode.swift",
         ("""        query[kSecAttrAccessGroup as String] = try account.hasPrefix("biometric.") ? self.environment.privateAccessGroup() : self.environment.sharedAccessGroup()
""",
          """        if account.hasPrefix("biometric.") {
            query[kSecAttrAccessGroup as String] = try self.environment.privateAccessGroup()
        } else {
            let group = try self.environment.sharedAccessGroup()
            if FruitgramKeychainGroups.shared.isAvailable(group) {
                query[kSecAttrAccessGroup as String] = group
            }
        }
""", 1),
         ("protocol PasscodeStorage {\n", KEYCHAIN_HELPER + "protocol PasscodeStorage {\n", 1))


def light_loading():
    """LiveContainer loads the app with dlopen, and +load methods run inside
    that call. One of them asked the system for access to photos: the answer
    needs another thread, which waits for the loader, and both stop for good
    (black screen on iOS 27). main.m runs this work after loading instead."""
    edit("submodules/LegacyComponents/Sources/TGMediaAssetsLibrary.m",
         ("""    TGMediaAssetsLibraryClass = [TGMediaAssetsModernLibrary class];

    [TGMediaAssetsLibraryClass authorizationStatus];
""", """    TGMediaAssetsLibraryClass = [TGMediaAssetsModernLibrary class];
""", 1))
    edit("submodules/AsyncDisplayKit/Source/ASDisplayNode.mm",
         ("+ (void)load\n", "+ (void)fruitgramLoad\n", 1))
    utils = "submodules/UIKitRuntimeUtils/Source/UIKitRuntimeUtils/"
    for name, count in {"NotificationCenterUtils.m": 1, "UIBarButtonItem+Proxy.m": 1,
                        "UIMenuItem+Icons.m": 2, "UINavigationItem+Proxy.m": 2,
                        "UIViewController+Navigation.m": 1, "UIWindow+OrientationChange.m": 1}.items():
        edit(utils + name, ("+ (void)load", "+ (void)fruitgramLoad", count))
    # These three properties of CALayer were made by the system on first use. It
    # only knows properties declared before the first layer was created, and
    # inside LiveContainer a layer may exist before the app is loaded: then the
    # app stopped with "unrecognized selector". Stored in the usual way instead.
    edit("submodules/AsyncDisplayKit/Source/_ASAsyncTransactionContainer.mm",
         ("#import <AsyncDisplayKit/_ASAsyncTransactionGroup.h>\n",
          "#import <AsyncDisplayKit/_ASAsyncTransactionGroup.h>\n#import <objc/runtime.h>\n", 1),
         ("@dynamic asyncdisplaykit_asyncLayerTransactions;\n", """
- (NSHashTable<_ASAsyncTransaction *> *)asyncdisplaykit_asyncLayerTransactions
{
  return objc_getAssociatedObject(self, @selector(asyncdisplaykit_asyncLayerTransactions));
}

- (void)asyncdisplaykit_setAsyncLayerTransactions:(NSHashTable<_ASAsyncTransaction *> *)transactions
{
  objc_setAssociatedObject(self, @selector(asyncdisplaykit_asyncLayerTransactions), transactions, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
""", 1),
         ("@dynamic asyncdisplaykit_currentAsyncTransaction;\n@dynamic asyncdisplaykit_asyncTransactionContainer;\n", """
- (_ASAsyncTransaction *)asyncdisplaykit_currentAsyncTransaction
{
  return objc_getAssociatedObject(self, @selector(asyncdisplaykit_currentAsyncTransaction));
}

- (void)asyncdisplaykit_setCurrentAsyncTransaction:(_ASAsyncTransaction *)transaction
{
  objc_setAssociatedObject(self, @selector(asyncdisplaykit_currentAsyncTransaction), transaction, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (BOOL)asyncdisplaykit_isAsyncTransactionContainer
{
  return [objc_getAssociatedObject(self, @selector(asyncdisplaykit_isAsyncTransactionContainer)) boolValue];
}

- (void)asyncdisplaykit_setAsyncTransactionContainer:(BOOL)asyncTransactionContainer
{
  objc_setAssociatedObject(self, @selector(asyncdisplaykit_isAsyncTransactionContainer), asyncTransactionContainer ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
""", 1))
    # Anything new in a later Telegram version must be looked at first.
    if os.environ.get("FRUITGRAM_LOCAL"):
        return
    known = {"TGMediaAssetImageSignals.m", "TGMediaAssetsLibrary.m"}
    for folder in ["submodules", "third-party"]:
        for path in (root / folder).rglob("*.m*"):
            if path.suffix in (".m", ".mm") and path.name not in known:
                if re.search(r"^\s*\+\s*\(\s*void\s*\)\s*load\b", path.read_text(encoding="utf-8", errors="replace"), re.M):
                    sys.exit(f"new +load method: {path.relative_to(root)}")


def key_from_file():
    """Reads the API key from fg.dat, which is added to the finished app."""
    edit("submodules/BuildConfig/Sources/BuildConfig.m",
         ("@interface BuildConfig () {\n", KEY_LOADER + "@interface BuildConfig () {\n", 1),
         ("""        _apiId = APP_CONFIG_API_ID;
        _apiHash = @(APP_CONFIG_API_HASH);
""",
          """        _apiId = APP_CONFIG_API_ID;
        _apiHash = @(APP_CONFIG_API_HASH);
        fruitgramReadKey(&_apiId, &_apiHash);
""", 1))


def readable_documents():
    """Lets the user take the crash report from the Files app."""
    edit("Telegram/BUILD",
         ("""    <key>UIFileSharingEnabled</key>
    <false/>
""",
          """    <key>UIFileSharingEnabled</key>
    <true/>
    <key>LSSupportsOpeningDocumentsInPlace</key>
    <true/>
""", 1))


APP_DELEGATE_HELPERS = """
/// Folder for accounts and messages. Normally the App Group container. When the
/// signature gives no access to it, a private folder of the app itself. The same
/// in LiveContainer: there one group folder would be shared by all copies.
private func fruitgramDataUrl(appGroupName: String) -> URL? {
    let fileManager = FileManager.default
    if getenv("LC_HOME_PATH") == nil, let url = fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupName) {
        let probe = url.appendingPathComponent(".fruitgram-probe")
        if (try? Data([1]).write(to: probe)) != nil {
            let _ = try? fileManager.removeItem(at: probe)
            return url
        }
    }
    guard let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
        return nil
    }
    let url = support.appendingPathComponent("Fruitgram", isDirectory: true)
    let _ = try? fileManager.createDirectory(at: url, withIntermediateDirectories: true, attributes: nil)
    return url
}

/// iOS accepts a background task only when Info.plist declares it for the
/// current bundle id. Sideloading tools change that id, and inside LiveContainer
/// the system checks LiveContainer's own list.
func fruitgramCanUseBackgroundTask(_ identifier: String) -> Bool {
    if getenv("LC_HOME_PATH") != nil {
        return false
    }
    guard let declared = Bundle.main.infoDictionary?["BGTaskSchedulerPermittedIdentifiers"] as? [String] else {
        return false
    }
    return declared.contains(where: { item in
        if item.hasSuffix("*") {
            return identifier.hasPrefix(String(item.dropLast()))
        } else {
            return item == identifier
        }
    })
}
"""

KEYCHAIN_HELPER = """#if !os(macOS)
/// Remembers which keychain groups the current signature may use.
private final class FruitgramKeychainGroups: @unchecked Sendable {
    static let shared = FruitgramKeychainGroups()

    private let lock = NSLock()
    private var known: [String: Bool] = [:]

    func isAvailable(_ group: String) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        if let value = self.known[group] {
            return value
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "org.fruitgram.probe",
            kSecAttrAccount as String: "probe",
            kSecAttrAccessGroup as String: group
        ]
        let value = SecItemCopyMatching(query as CFDictionary, nil) != errSecMissingEntitlement
        self.known[group] = value
        return value
    }
}
#endif

"""

KEY_LOADER = """// fg.dat: "FGK1", then "<api id>:<api hash>" mixed with a fixed pattern.
static void fruitgramReadKey(int32_t *apiId, NSString * __strong *apiHash) {
    NSString *path = [[NSBundle mainBundle] pathForResource:@"fg" ofType:@"dat"];
    NSData *data = path == nil ? nil : [NSData dataWithContentsOfFile:path];
    if (data.length < 8 || memcmp(data.bytes, "FGK1", 4) != 0) {
        NSLog(@"Fruitgram: API key file is missing");
        return;
    }
    NSMutableData *plain = [[data subdataWithRange:NSMakeRange(4, data.length - 4)] mutableCopy];
    uint8_t *bytes = (uint8_t *)plain.mutableBytes;
    for (NSUInteger i = 0; i < plain.length; i++) {
        bytes[i] ^= (uint8_t)(0x5a + i * 31);
    }
    NSString *text = [[NSString alloc] initWithData:plain encoding:NSUTF8StringEncoding];
    NSArray<NSString *> *parts = [text componentsSeparatedByString:@":"];
    if (parts.count == 2 && parts[0].intValue > 0 && parts[1].length == 32) {
        *apiId = parts[0].intValue;
        *apiHash = parts[1];
    }
}

"""


def copy_sources(source=REPO / "swift"):
    """New files of Fruitgram; swift/ has the same folders as Telegram-iOS."""
    files = [path for path in source.glob("submodules/**/*") if path.is_file()]
    for path in files:
        target = root / path.relative_to(source)
        if target.exists():
            sys.exit(f"{path.relative_to(source)}: Telegram has a file with this name")
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(path, target)
    print(f"new files: {len(files)}")


write_configuration()
limit_build_load()
rename_app()
# FRUITGRAM_LOCAL=1: only the sources, without the tools of the build machine.
if not os.environ.get("FRUITGRAM_LOCAL"):
    skip_profile_expiration_check()
    use_x86_64_tools()
remove_ios27_api_uses()
launch_without_apple_permissions()
light_loading()
key_from_file()
readable_documents()
copy_sources()
features_core.apply(edit)
features_ui.apply(edit)
# FRUITGRAM_DEMO=1: a test build that shows all screens without a real account.
if os.environ.get("FRUITGRAM_DEMO"):
    sys.path.insert(0, str(REPO / "tests" / "demo"))
    import demo_patch
    copy_sources(REPO / "tests" / "demo")
    demo_patch.apply(edit)
