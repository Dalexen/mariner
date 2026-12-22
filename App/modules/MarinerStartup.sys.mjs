// One-time setup of the engine, shared by every window.
// Loading this module is enough to register Gecko's own helpers for find, forms, video and so on.
import "resource://gre/modules/ActorManagerParent.sys.mjs";

// Modules that are only loaded when first used, to keep launch quick.
const lazy = {};
// Each name on the left is imported from the address on the right.
ChromeUtils.defineESModuleGetters(lazy, {
  RemoteSecuritySettings: "resource://gre/modules/psm/RemoteSecuritySettings.sys.mjs", // Certificate revocation data.
  SafeBrowsing: "resource://gre/modules/SafeBrowsing.sys.mjs", // Tracker lists use the same machinery.
});

// The part of Mariner that belongs to no single window.
export const MarinerStartup = {
  // The bundled page behind the Home button.
  homePage: "resource://mariner-home/home.html",
  // Becomes true once setup is done.
  started: false,

  // Prepares the engine; calling it again does nothing.
  start() {
    // Never run twice.
    if (this.started) {
      return; // Everything is in place already.
    }
    // Remember that setup has begun.
    this.started = true;
    // Gives Gecko's own pages Mariner's name; without it, their texts stay empty.
    this.registerTexts();
    // Registers Mariner's helpers.
    this.registerActors();
    // Makes Mariner answer when a site asks for a permission.
    this.registerPermissionPrompt();
    // The rest is not urgent, so it waits until the first window is up.
    ChromeUtils.idleDispatch(() => this.startServices());
  },

  // Starts the services that fetch security data.
  startServices() {
    // Several of Gecko's own services wait for this announcement, which Firefox makes as well.
    Services.obs.notifyObservers(null, "browser-idle-startup-tasks-finished");
    // A failure in one service must not stop the other one.
    for (const start of [
      () => lazy.SafeBrowsing.init(), // Tracker lists.
      () => lazy.RemoteSecuritySettings.init(), // Revoked certificates.
    ]) {
      // Try to start this one.
      try {
        start(); // Runs in the background from here on.
      } catch (error) { // The service did not start.
        console.error("Mariner could not start a service:", error); // Leaves a trace for bug reports.
      }
    }
  },

  // Adds Mariner's folder of texts to Gecko's own.
  registerTexts() {
    // The engine looks in every folder that is registered here.
    L10nRegistry.getInstance().registerSources([
      new L10nFileSource("5-mariner", "app", ["en-US"], "resource://mariner/localization/{locale}/"), // The name, its group, its languages and its place.
    ]);
  },

  // Tells Gecko which of Mariner's scripts to load beside web pages.
  registerActors() {
    // Watches clicks, icons and context menus in every page and frame.
    ChromeUtils.registerWindowActor("Mariner", {
      parent: { esModuleURI: "resource:///actors/MarinerParent.sys.mjs" }, // The trusted half.
      child: { // The half that touches the page.
        esModuleURI: "resource://mariner/actors/MarinerChild.sys.mjs", // The half inside the page's process.
        events: { // What it listens for.
          DOMContentLoaded: {}, // The page's structure is ready, so its icon is known.
          contextmenu: { mozSystemGroup: true }, // Runs after the page's own handlers.
          chromelinkclick: { capture: true, mozSystemGroup: true }, // Middle-click and Command-click.
        },
      },
      allFrames: true, // Frames get the same treatment as whole pages.
    });
    // Shows alert(), confirm(), prompt() and sign-in requests as native sheets.
    ChromeUtils.registerWindowActor("Prompt", {
      parent: { esModuleURI: "resource:///actors/PromptParent.sys.mjs" }, // Gecko supplies the other half.
      includeChrome: true, // Also covers dialogs that the engine itself opens.
      allFrames: true, // Frames may ask as well.
    });
    // Carries the full screen handshake between page and window.
    ChromeUtils.registerWindowActor("DOMFullscreen", {
      parent: { esModuleURI: "resource:///actors/DOMFullscreenParent.sys.mjs" }, // The window's side.
      child: { // The half that touches the page.
        esModuleURI: "resource://mariner/actors/DOMFullscreenChild.sys.mjs", // The page's side.
        events: { // What it listens for.
          "MozDOMFullscreen:Request": {}, // A page wants to fill the screen.
          "MozDOMFullscreen:Entered": {}, // It now does.
          "MozDOMFullscreen:NewOrigin": {}, // Another site took over the screen.
          "MozDOMFullscreen:Exit": {}, // The page wants out.
          "MozDOMFullscreen:Exited": {}, // It is out.
        },
      },
      allFrames: true, // Embedded players live in frames.
    });
  },

  // Registers the object that answers location, notification and similar requests.
  registerPermissionPrompt() {
    // The object itself.
    const prompt = {
      QueryInterface: ChromeUtils.generateQI(["nsIContentPermissionPrompt"]), // Its interface.
      prompt: request => this.askPermission(request), // Its only method.
    };
    // Gecko creates such objects through a factory.
    const factory = {
      QueryInterface: ChromeUtils.generateQI(["nsIFactory"]), // The factory's interface.
      createInstance: iid => prompt.QueryInterface(iid), // The same object serves every request.
    };
    // Puts the factory where Gecko will look for it.
    Components.manager.QueryInterface(Ci.nsIComponentRegistrar).registerFactory(
      Components.ID("{4b1f2f0e-6c0b-4c39-9d1f-6d4e0f6b7a21}"), // An id made up for this purpose.
      "Mariner permission prompt", // A readable label.
      "@mozilla.org/content-permission/prompt;1", // The name that Gecko looks up.
      factory, // What it gets.
    );
  },

  // Asks the user about one permission request.
  async askPermission(request) {
    // Gecko sends a list, but in practice it has one entry.
    const type = request.types.queryElementAt(0, Ci.nsIContentPermissionType).type;
    // The site that asks.
    const principal = request.principal;
    // The answer the user gave earlier, if there is one.
    const saved = Services.perms.testExactPermissionFromPrincipal(principal, type);
    // An earlier yes still counts.
    if (saved === Services.perms.ALLOW_ACTION) {
      return request.allow(); // No need to ask again.
    }
    // An earlier no still counts too.
    if (saved === Services.perms.DENY_ACTION) {
      return request.cancel(); // No need to ask again.
    }
    // How each request reads in the question.
    const wishes = {
      geolocation: "know your location", // Maps and weather.
      "desktop-notification": "send you notifications", // Mail and chat.
      "persistent-storage": "keep data on this Mac", // Offline apps.
    };
    // The window that shows the page.
    const window = request.element?.documentGlobal;
    // Unknown kinds of request, and requests without a window, are refused.
    if (!wishes[type] || !window?.Mariner) {
      return request.cancel(); // The safe answer.
    }
    // Ask with a native sheet.
    const answer = await window.Mariner.ask({
      title: `Allow ${principal.host} to ${wishes[type]}?`, // Names the site and its wish.
      text: "Mariner remembers your answer for this site.", // What the answer means.
      buttons: ["Allow", "Don\u2019t Allow"], // The choices.
      cautious: true, // Return must not grant a permission by accident.
    });
    // Only the first button means yes; closing the sheet does not.
    const allowed = answer.button === 0;
    // Remember a real answer, but never one from a private window.
    if (answer.button >= 0 && !principal.privateBrowsingId) {
      // Yes and no are both worth remembering.
      Services.perms.addFromPrincipal(principal, type, allowed ? Services.perms.ALLOW_ACTION : Services.perms.DENY_ACTION);
    }
    // Pass the answer on to the page.
    return allowed ? request.allow() : request.cancel();
  },

  // Opens a browser window.
  openWindow({ addresses = [], isPrivate = false } = {}) {
    // Private windows never touch the history or the cookie store.
    const features = "chrome,all,dialog=no,resizable" + (isPrivate ? ",private" : "");
    // Arguments travel in Gecko's own string type.
    const argument = Cc["@mozilla.org/supports-string;1"].createInstance(Ci.nsISupportsString);
    // JSON keeps several addresses in one string.
    argument.data = JSON.stringify(addresses);
    // No parent window, so it stays open when others close.
    return Services.ww.openWindow(null, "chrome://mariner/content/navigator.xhtml", "_blank", features, argument);
  },
};
