// The document Gecko opens for each new browser window.
pref("toolkit.defaultChromeURI", "chrome://mariner/content/navigator.xhtml");
// Adds "Firefox/153.0" to the user agent, so sites send their Gecko pages.
pref("general.useragent.compatMode.firefox", true);
// Links that ask for a new window open in a tab.
pref("browser.link.open_newwindow", 3);
// That also holds for script popups that ask for a certain size.
pref("browser.link.open_newwindow.restriction", 0);
// Blocks popups that no click asked for.
pref("dom.disable_open_during_load", true);
// Gives every site its own operating system process.
pref("fission.autostart", true);
// Blocks known trackers in every window, not just private ones.
pref("privacy.trackingprotection.enabled", true);
// Blocks scripts that identify a computer by its quirks.
pref("privacy.trackingprotection.fingerprinting.enabled", true);
// Blocks scripts that mine cryptocurrency.
pref("privacy.trackingprotection.cryptomining.enabled", true);
// Blocks social network trackers.
pref("privacy.trackingprotection.socialtracking.enabled", true);
// Keeps each site's cookies in a jar of their own.
pref("network.cookie.cookieBehavior", 5);
// Tells sites not to sell or share the visitor's data.
pref("privacy.globalprivacycontrol.enabled", true);
// Tries a secure connection first and falls back if there is none.
pref("dom.security.https_first", true);
// Turns telemetry uploads off.
pref("datareporting.healthreport.uploadEnabled", false);
// Stops telemetry from being prepared at all.
pref("datareporting.policy.dataSubmissionEnabled", false);
// Marks the telemetry switch as off for the engine's own checks.
pref("toolkit.telemetry.enabled", false);
// Leaves no telemetry server to talk to.
pref("toolkit.telemetry.server", "");
// Turns off remotely run experiments.
pref("app.normandy.enabled", false);
// Mariner must never install Firefox's updates over itself.
pref("app.update.enabled", false);
// Belt and braces: the updater never downloads by itself either.
pref("app.update.auto", false);
// Google's lookup service needs an API key of its own, so malware checks are off.
pref("browser.safebrowsing.malware.enabled", false);
// Phishing checks use the same service and are off for the same reason.
pref("browser.safebrowsing.phishing.enabled", false);
// Download checks use the same service and are off for the same reason.
pref("browser.safebrowsing.downloads.enabled", false);
// Saves downloads straight to the chosen folder.
pref("browser.download.useDownloadDir", true);
// 1 means the user's own Downloads folder.
pref("browser.download.folderList", 1);
// Saves files of an unknown type instead of asking about each one.
pref("browser.download.always_ask_before_handling_new_types", false);
// Mariner has no password manager yet, so it never offers to save one.
pref("signon.rememberSignons", false);
// Mariner has no camera and microphone prompt yet, so that API is switched off.
pref("media.navigator.enabled", false);
// Screen sharing has no prompt yet either.
pref("media.getdisplaymedia.enabled", false);
// Follows the Mac's own scroll gestures instead of middle-click scrolling.
pref("general.autoScroll", false);
// Lets a page fill the screen without the engine's own fade.
pref("full-screen-api.transition-duration.enter", "0 0");
// The same on the way back.
pref("full-screen-api.transition-duration.leave", "0 0");
// Allows full screen at all.
pref("full-screen-api.enabled", true);
// Removes the engine's own full screen notice, which needs Firefox's window.
pref("full-screen-api.warning.timeout", 0);
// Swipe left with two fingers to go back.
pref("browser.gesture.swipe.left", "Browser:BackOrBackDuplicate");
// Swipe right with two fingers to go forward.
pref("browser.gesture.swipe.right", "Browser:ForwardOrForwardDuplicate");
// Shows the built-in PDF viewer.
pref("pdfjs.disabled", false);
// Leaves out the viewer's paid-for and experimental buttons.
pref("pdfjs.enableAltText", false);
// Silences the engine's first run pages.
pref("startup.homepage_welcome_url", "");
// Silences the engine's "what's new" page after an update.
pref("startup.homepage_override_url", "");
// Uses the Mac's own print dialog.
pref("print.prefer_system_dialog", true);
// Records visits, which feeds the history and the suggestions.
pref("places.history.enabled", true);
// Locks web pages' processes in macOS's sandbox at Firefox's own release level.
pref("security.sandbox.content.level", 3);
// Cuts those processes off from the window server too.
pref("security.sandbox.content.mac.disconnect-windowserver", true);
// Keeps the sandbox from filling the system log.
pref("security.sandbox.logging.enabled", false);
// Refuses insecure scripts inside secure pages.
pref("security.mixed_content.block_active_content", true);
// Never lets the privileged process run scripts from the web.
pref("security.allow_parent_unrestricted_js_loads", false);
// Gives the browser's own pages a process apart from the web's.
pref("browser.tabs.remote.separatePrivilegedContentProcess", true);
// Lets the user go past a bad certificate after a clear warning.
pref("security.certerrors.permanentOverride", true);
// Keeps the technical part of that warning folded in.
pref("browser.xul.error_pages.expert_bad_cert", false);
// Cookies stay apart in private windows as well.
pref("network.cookie.cookieBehavior.pbmode", 5);
// The switch that makes the "do not sell" signal work at all.
pref("privacy.globalprivacycontrol.functionality.enabled", true);
// Sends that signal in private windows as well.
pref("privacy.globalprivacycontrol.pbmode.enabled", true);
// Scripts may not push the window behind others.
pref("dom.disable_window_flip", true);
// Scripts may not move or resize the user's window.
pref("dom.disable_window_move_resize", true);
// Lets other apps handle addresses that Mariner does not know.
pref("network.protocol-handler.expose-all", true);
// Mail links belong to the mail app.
pref("network.protocol-handler.expose.mailto", false);
// Opens the mail app without a second question.
pref("network.protocol-handler.warn-external.mailto", false);
// Notices when the Mac loses its connection.
pref("network.manage-offline-status", true);
// Remembers up to fifty pages for each tab's Back button.
pref("browser.sessionhistory.max_entries", 50);
// Zooms pictures along with the text.
pref("browser.zoom.full", true);
// Scrolls sideways while Shift is held.
pref("mousewheel.with_shift.action", 1);
// Keeps a process ready, so that new tabs open faster.
pref("dom.ipc.processPrelaunch.enabled", true);
// Shows PDF files that a server labels as unknown data.
pref("pdfjs.handleOctetStream", true);
// Only real errors of the history database go to the log.
pref("places.loglevel", "Error");
// Where the engine's error pages send people for more help.
pref("app.support.baseURL", "https://support.mozilla.org/1/firefox/%VERSION%/%OS%/%LOCALE%/");
// The JSON viewer is part of Firefox's developer tools, which Mariner leaves out.
pref("devtools.jsonview.enabled", false);
