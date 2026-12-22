"use strict"; // Turns silent mistakes into errors.

// Modules that are only loaded when first used, to keep launch quick.
const lazy = {};
// Each name on the left is imported from the address on the right.
ChromeUtils.defineESModuleGetters(lazy, {
  ctypes: "resource://gre/modules/ctypes.sys.mjs", // Calls native functions.
  Downloads: "resource://gre/modules/Downloads.sys.mjs", // The download list.
  PlacesUtils: "resource://gre/modules/PlacesUtils.sys.mjs", // Bookmarks and history.
  PrivateBrowsingUtils: "resource://gre/modules/PrivateBrowsingUtils.sys.mjs", // Recognises private windows.
  MarinerStartup: "resource:///modules/MarinerStartup.sys.mjs", // Setup shared by all windows.
});

// The rights of the application itself, used for addresses that the user typed.
const SYSTEM = Services.scriptSecurityManager.getSystemPrincipal();

// Everything that this window can do. Swift gives the orders, and Gecko carries them out.
const Mariner = {
  tabs: [], // The open tabs, from left to right.
  selected: null, // The tab that is showing.
  nextId: 1, // The number for the next new tab.
  closed: [], // Addresses of recently closed tabs, newest last.
  questions: new Map(), // Native sheets that wait for an answer.
  downloads: new Map(), // Downloads by the number that Swift knows them by.
  isPrivate: false, // Set in start().

  // ---- Bridge to Swift ----

  // Finds the Swift functions and introduces this window to them.
  connect() {
    const { ctypes } = lazy; // A short name for the module.
    const { char, void_t: nothing, default_abi: abi } = ctypes; // The C types in use.
    const program = Services.dirsvc.get("XREExeF", Ci.nsIFile).path; // The Swift program itself.
    this.library = ctypes.open(program); // Already loaded, so this only finds it.
    const attach = this.library.declare("mariner_attach", abi, nothing, char.ptr); // Introduces a window.
    this.nativePost = this.library.declare("mariner_post", abi, nothing, char.ptr, char.ptr); // Sends a message.
    this.nativeDetach = this.library.declare("mariner_detach", abi, nothing, char.ptr); // Says goodbye.
    this.handle = window.docShell.treeOwner.QueryInterface(Ci.nsIInterfaceRequestor).getInterface(Ci.nsIBaseWindow).nativeHandle; // The NSWindow's address.
    attach(this.handle); // From here on, Swift draws into this window.
    this.worker = new ChromeWorker("chrome://mariner/content/orders.js"); // Waits for Swift's orders.
    this.worker.onmessage = ({ data }) => this.receive(data); // Carries them out.
    this.worker.postMessage({ program, handle: this.handle }); // Start waiting.
  },

  // Sends a message to Swift.
  post(type, data = {}) {
    // After the goodbye there is nobody to talk to.
    if (this.nativePost) {
      this.nativePost(this.handle, JSON.stringify({ type, ...data })); // Both sides speak JSON.
    }
  },

  // Takes an order from Swift.
  receive(text) {
    const order = JSON.parse(text); // What to do.
    const action = this.actions[order.action]; // How to do it.
    // Orders come from the same program, so an unknown one is a bug.
    if (!action) {
      console.error("Mariner: unknown order", order.action); // Leaves a trace.
      return; // Nothing to run.
    }
    // Errors inside must not get lost.
    Promise.resolve()
      .then(() => action.call(this, order)) // Run it.
      .catch(error => console.error("Mariner:", order.action, error)); // Leave a trace.
  },

  // Shows a native sheet and waits for the answer.
  ask(question, onCancel) {
    const id = Services.uuid.generateUUID().toString(); // Links the answer to the question.
    return new Promise(resolve => { // Fulfilled by answer().
      this.questions.set(id, resolve); // Called when the answer arrives.
      onCancel?.(() => { // Tells the caller how to withdraw the question.
        this.post("cancelQuestion", { id }); // Takes the sheet down.
        this.answer({ id, button: -1 }); // And counts as "dismissed".
      });
      this.post("question", { id, ...question }); // Shows the sheet.
    });
  },

  // Hands an answer to whoever asked.
  answer(reply) {
    this.questions.get(reply.id)?.(reply); // Continues the code that waited.
    this.questions.delete(reply.id); // Each question is answered once.
  },

  // ---- Life of the window ----

  // Sets the window up.
  start() {
    lazy.MarinerStartup.start(); // Does nothing if an earlier window did it.
    this.isPrivate = lazy.PrivateBrowsingUtils.isWindowPrivate(window); // Private windows leave no traces.
    this.pages = document.getElementById("pages"); // Where the pages go.
    window.docShell.treeOwner // The object that owns this window.
      .QueryInterface(Ci.nsIInterfaceRequestor) // Asks the window's owner...
      .getInterface(Ci.nsIAppWindow).XULBrowserWindow = this.hoverListener; // ...to report links under the pointer.
    window.browserDOMWindow = this.windowOpener; // Receives the pages that links and scripts open.
    this.connect(); // Meet Swift.
    this.watchLibrary(); // Follow bookmarks and downloads.
    const addresses = JSON.parse(window.arguments?.[0] || "[]"); // Written by MarinerStartup.openWindow().
    this.post("ready", { isPrivate: this.isPrivate, addresses }); // Swift decides what to show.
  },

  // Takes the window down.
  stop() {
    lazy.PlacesUtils.observers.removeListener(this.bookmarkEvents, this.onBookmarks); // Stop following bookmarks.
    this.downloadList?.removeView(this.downloadView); // Stop following downloads.
    for (const id of [...this.questions.keys()]) { // A copy, because the map shrinks on the way.
      this.answer({ id, button: -1 }); // Nobody can answer now.
    }
    this.nativeDetach(this.handle); // Swift lets go of the window.
    this.nativePost = null; // Later messages go nowhere.
    // Without windows Mariner has nothing to do, so it quits.
    if (![...Services.wm.getEnumerator("navigator:browser")].some(other => other !== window && !other.closed)) {
      Services.startup.quit(Ci.nsIAppStartup.eAttemptQuit); // Waits for downloads and databases.
    }
  },

  // ---- Tabs ----

  // Opens a tab and returns it.
  newTab({ url = "", background = false, after = null, triggeringPrincipal = SYSTEM, openWindowInfo = null, load = true } = {}) {
    const browser = document.createXULElement("browser"); // The element that shows a page.
    const attributes = { // What the element needs before it can load anything.
      type: "content", // Its page has no special rights.
      messagemanagergroup: "browsers", // The group that Gecko's helpers expect.
      maychangeremoteness: "true", // Each site may move it to another process.
      tooltip: "page-tooltip", // Where title texts appear.
      autocompletepopup: "PopupAutoComplete", // Where form suggestions appear.
      nodefaultsrc: "true", // Loads nothing by itself.
      remote: "true", // The page runs outside this process.
    };
    // Set them all before the element comes to life.
    for (const [name, value] of Object.entries(attributes)) {
      browser.setAttribute(name, value); // One at a time.
    }
    // A page that opened this tab may stay in touch with it.
    if (openWindowInfo) {
      browser.openWindowInfo = openWindowInfo; // Connects the two.
      // A page in the main process can only be linked to a page there.
      if (!openWindowInfo.isRemote) {
        browser.removeAttribute("remote"); // Rare: only Gecko's own pages do this.
      }
    }
    const tab = { // Everything that is known about the tab.
      id: this.nextId++, // Swift's name for the tab.
      browser, // The element made above.
      title: "", // Filled in by the page.
      icon: "", // Filled in by the page.
      loading: false, // Whether data is on its way.
      progress: 0, // From 0 to 1.
      security: "none", // "secure", "warning" or "none".
      status: "", // Gecko's own words for what it is doing.
    };
    const place = after ? this.tabs.findIndex(other => other.browser === after) + 1 : this.tabs.length; // Beside its origin, or last.
    this.tabs.splice(place, 0, tab); // Put it in line.
    this.pages.append(browser); // This brings the element to life.
    this.listen(tab); // Follow its progress.
    browser.docShellIsActive = false; // Hidden pages use less power.
    // Something may already be on its way into this tab.
    if (load && url) {
      this.load(tab, url, triggeringPrincipal); // Fetch the page.
    }
    // Show it, unless it was meant to wait.
    if (!background || !this.selected) {
      this.select(tab); // This also tells Swift.
    } else { // It opens behind the front tab.
      this.postTabs(); // Swift adds it to the strip.
    }
    return tab; // For callers that need it.
  },

  // Loads an address into a tab.
  load(tab, url, triggeringPrincipal = SYSTEM) {
    const flags = Ci.nsIWebNavigation.LOAD_FLAGS_NONE; // An ordinary visit.
    tab.browser.fixupAndLoadURIString(url, { triggeringPrincipal, loadFlags: flags }); // Gecko does the rest.
  },

  // Brings a tab to the front.
  select(tab) {
    // The tab that was showing goes to sleep.
    if (this.selected && this.selected !== tab) {
      this.selected.browser.removeAttribute("selected"); // The style sheet hides it.
      this.selected.browser.removeAttribute("primary"); // It is no longer the main page.
      this.selected.browser.docShellIsActive = false; // Timers and films slow down.
    }
    this.selected = tab; // The new one.
    tab.browser.setAttribute("selected", "true"); // The style sheet shows it.
    tab.browser.setAttribute("primary", "true"); // Gecko treats it as the main page.
    tab.browser.docShellIsActive = true; // Full speed.
    tab.browser.focus(); // Typing goes to the page.
    this.postTabs(); // Swift marks it in the strip.
    this.postPage(); // Swift updates the location field.
  },

  // Brings the tab with this element to the front.
  selectBrowser(browser) {
    const tab = this.tabOf(browser); // The tab in question.
    // It may be in front already.
    if (tab && tab !== this.selected) {
      this.select(tab); // Otherwise fetch it.
    }
  },

  // Finds the tab that owns an element.
  tabOf(browser) {
    return this.tabs.find(tab => tab.browser === browser); // Missing if it was closed.
  },

  // Finds the tab that Swift means.
  tabById(id) {
    return this.tabs.find(tab => tab.id === id); // Missing if it was closed.
  },

  // Closes a tab, after asking its page.
  async close(tab) {
    // A page with unsaved work may object.
    if (!tab || tab.closing) {
      return; // Closed already, or about to be.
    }
    tab.closing = true; // A second click changes nothing.
    // Only a page that is alive can object.
    if (tab.browser.isRemoteBrowser && !(await this.mayLeave(tab))) {
      tab.closing = false; // The user chose to stay.
      return; // Keep the tab.
    }
    this.remove(tab); // Now it really goes.
  },

  // Asks a page whether it may be left.
  async mayLeave(tab) {
    // A page that hangs or has crashed cannot answer.
    try {
      return (await tab.browser.asyncPermitUnload()).permitUnload; // Shows the question if needed.
    } catch { // The page is already gone.
      return true; // Then leaving is fine.
    }
  },

  // Asks every page of this window whether it may be left.
  async mayClose() {
    // From left to right.
    for (const tab of this.tabs) {
      // One objection is enough.
      if (!(await this.mayLeave(tab))) {
        this.select(tab); // Show who objected.
        return false; // The window has to stay.
      }
    }
    return true; // Nobody minds.
  },

  // Removes a tab for good.
  remove(tab) {
    const index = this.tabs.indexOf(tab); // Its place in line.
    // It may have vanished while a question was open.
    if (index < 0) {
      return; // Nothing left to do.
    }
    const url = tab.browser.currentURI?.spec ?? ""; // Where it was.
    // Private windows remember nothing, and empty tabs are not worth it.
    if (!this.isPrivate && /^(https?|file):/.test(url)) {
      this.closed.push(url); // For "Reopen Closed Tab".
      this.closed.splice(0, this.closed.length - 25); // Keep only the last 25.
    }
    this.tabs.splice(index, 1); // Take it out of line.
    this.unlisten(tab); // Stop following it.
    tab.browser.remove(); // Ends the page.
    // The last tab takes the window with it.
    if (!this.tabs.length) {
      this.selected = null; // Nothing is showing.
      window.close(); // Runs stop().
    } else if (this.selected === tab) { // The front tab was closed.
      this.selected = null; // Its element is gone.
      this.select(this.tabs[Math.min(index, this.tabs.length - 1)]); // The neighbour takes over.
    } else { // A tab in the background was closed.
      this.postTabs(); // Swift takes it out of the strip.
    }
  },

  // ---- Following a page ----

  // Starts to follow a tab.
  listen(tab) {
    const { browser } = tab; // A short name.
    tab.listener = this.progressListener(tab); // Kept, because Gecko only holds it weakly.
    tab.events = { // What the tab reacts to.
      pagetitlechanged: () => this.titleChanged(tab), // The page has a new title.
      DOMWindowClose: event => this.closedByScript(tab, event), // The page called window.close().
      "oop-browser-crashed": () => this.crashed(tab), // The page's process died.
      DidChangeBrowserRemoteness: () => this.attach(tab), // The page moved to another process.
    };
    // Listen to each of them.
    for (const [name, handler] of Object.entries(tab.events)) {
      browser.addEventListener(name, handler); // Removed in unlisten().
    }
    this.attach(tab); // Progress reports come by another way.
  },

  // Asks for progress reports.
  attach(tab) {
    // It may be attached already, and doing it twice would double each report.
    try {
      tab.browser.removeProgressListener(tab.listener); // Throws if it was not attached.
    } catch {} // Which is fine.
    tab.browser.addProgressListener(tab.listener, Ci.nsIWebProgress.NOTIFY_ALL); // Every kind of report.
  },

  // Stops following a tab.
  unlisten(tab) {
    // Undo what listen() did.
    for (const [name, handler] of Object.entries(tab.events)) {
      tab.browser.removeEventListener(name, handler); // One at a time.
    }
    // The page may be half gone already.
    try {
      tab.browser.removeProgressListener(tab.listener); // Throws if it was not attached.
    } catch {} // Which is fine.
  },

  // Makes the object that receives Gecko's progress reports.
  progressListener(tab) {
    const flags = Ci.nsIWebProgressListener; // A short name for the constants.
    const changed = () => tab === this.selected && this.postPage(); // Only the front tab has a location field.
    return { // The methods that Gecko calls.
      QueryInterface: ChromeUtils.generateQI(["nsIWebProgressListener", "nsISupportsWeakReference"]), // Its interfaces.
      // A load begins or ends.
      onStateChange: (progress, request, state) => {
        // Frames load all the time; only the page itself counts.
        if (!progress.isTopLevel || !(state & flags.STATE_IS_NETWORK)) {
          return; // Not interesting.
        }
        tab.loading = !!(state & flags.STATE_START); // On at the start, off at the end.
        tab.progress = tab.loading ? 0.05 : 1; // A sliver shows that something happens.
        tab.status = ""; // Old words no longer apply.
        this.postTabs(); // The strip shows a spinner.
        changed(); // The throbber starts or stops.
      },
      // Data arrives.
      onProgressChange: (progress, request, self, selfMax, total, totalMax) => {
        // The size is not always known.
        if (tab.loading && totalMax > 0) {
          tab.progress = Math.min(0.95, Math.max(tab.progress, total / totalMax)); // It never runs backwards.
          changed(); // Moves the bar.
        }
      },
      // The address changes.
      onLocationChange: (progress, request, location, state) => {
        // Frames have addresses too.
        if (!progress.isTopLevel) {
          return; // Not interesting.
        }
        // A real move, not a jump inside the page.
        if (!(state & flags.LOCATION_CHANGE_SAME_DOCUMENT)) {
          tab.icon = ""; // The old site's icon no longer fits.
          tab.title = tab.browser.contentTitle; // Pages from the cache do not announce their title again.
        }
        this.postTabs(); // The strip may need a new name.
        changed(); // The location field follows.
      },
      // Gecko says what it is doing.
      onStatusChange: (progress, request, status, message) => {
        tab.status = message; // For example "Waiting for example.com".
        changed(); // The status bar shows it.
      },
      // The padlock changes.
      onSecurityChange: (progress, request, state) => {
        const secure = state & flags.STATE_IS_SECURE; // Encrypted, and the certificate is good.
        const broken = state & flags.STATE_IS_BROKEN; // Encrypted, but with insecure parts.
        tab.security = secure ? "secure" : broken ? "warning" : "none"; // Three cases are enough.
        changed(); // The padlock follows.
      },
      // Trackers were blocked, or the like.
      onContentBlockingEvent: () => {}, // Not shown yet.
    };
  },

  // Takes over a page's new title.
  titleChanged(tab) {
    tab.title = tab.browser.contentTitle; // May be empty.
    this.postTabs(); // The strip shows it.
    // The window's own title is what Mission Control and the Window menu show.
    if (tab === this.selected) {
      document.title = tab.title || "Mariner"; // Never empty.
    }
  },

  // Obeys a page that closes itself.
  closedByScript(tab, event) {
    event.preventDefault(); // Otherwise Gecko would close the whole window.
    this.remove(tab); // The page has made up its mind.
  },

  // Deals with a page whose process died.
  async crashed(tab) {
    tab.loading = false; // Nothing is on its way any more.
    tab.icon = ""; // The icon belonged to the lost page.
    const url = tab.browser.currentURI.spec; // Where it was.
    const answer = await this.ask({ // Explain what happened.
      title: "This page stopped working", // What happened.
      text: "The process that ran the page has ended. Your other tabs are not affected.", // What it means.
      buttons: ["Reload", "Close Tab"], // What can be done.
    });
    // The tab may have been closed while the sheet was up.
    if (!this.tabs.includes(tab)) {
      return; // Nothing to repair.
    }
    // Start again, or give up.
    if (answer.button === 0) {
      this.load(tab, url); // Gecko starts a fresh process.
    } else { // The user wants the tab closed.
      this.remove(tab); // There is no page to ask.
    }
  },

  // Fetches a page's icon.
  async loadIcon(browser, href, principal) {
    const tab = this.tabOf(browser); // The tab to decorate.
    const page = browser.currentURI?.spec; // The page it belongs to.
    // The tab may be gone.
    if (!tab) {
      return; // Nothing to decorate.
    }
    // Icons are optional, so failures are silent.
    try {
      const channel = Services.io.newChannel(href, null, null, null, principal, null, Ci.nsILoadInfo.SEC_ALLOW_CROSS_ORIGIN_INHERITS_SEC_CONTEXT, Ci.nsIContentPolicy.TYPE_INTERNAL_IMAGE_FAVICON); // Loaded with the page's rights, not the browser's.
      const icon = await this.readImage(channel); // A data: address with the picture inside.
      // The user may have moved on while it loaded.
      if (icon && browser.currentURI?.spec === page) {
        tab.icon = icon; // Decorate the tab.
        this.postTabs(); // Swift draws it.
      }
    } catch {} // The tab simply keeps its plain look.
  },

  // Reads a small picture and packs it into a data: address.
  readImage(channel) {
    return new Promise((resolve, reject) => { // Finished when the picture has arrived.
      const chunks = Cc["@mozilla.org/network/stream-loader;1"].createInstance(Ci.nsIStreamLoader); // Collects all the bytes.
      chunks.init({ // Prepare for the bytes.
        onStreamComplete(loader, context, status, length, bytes) { // All bytes are here.
          const type = Components.isSuccessCode(status) ? channel.contentType : ""; // Empty on failure.
          // Real pictures only, and no giants.
          if (!type.startsWith("image/") || !length || length > 256 * 1024) {
            reject(new Error("not a usable icon")); // Caught by loadIcon().
            return; // Nothing to pack.
          }
          let binary = ""; // btoa() wants a string with one character for each byte.
          for (const byte of bytes) { // One after the other.
            binary += String.fromCharCode(byte); // Byte by byte; icons are small.
          }
          resolve(`data:${type};base64,${btoa(binary)}`); // Pack it.
        },
      });
      channel.asyncOpen(chunks); // Start the download.
    });
  },

  // ---- Reports to Swift ----

  // Describes the tab strip.
  postTabs() {
    this.post("tabs", { // One list for the whole strip.
      selected: this.selected?.id ?? 0, // The front tab.
      tabs: this.tabs.map(tab => ({ // What Swift needs to know of each tab.
        id: tab.id, // Its name between the two sides.
        title: tab.title, // Swift finds a substitute for an empty one.
        url: this.displayAddress(tab), // For the substitute and for restoring.
        icon: tab.icon, // A picture, or nothing.
        loading: tab.loading, // Shows a spinner.
      })),
    });
  },

  // Describes the page in front.
  postPage() {
    const tab = this.selected; // The front tab.
    // A window without tabs is about to close.
    if (!tab) {
      return; // Nothing to describe.
    }
    this.post("page", { // Everything that the bars show.
      id: tab.id, // Which tab this is about.
      url: this.displayAddress(tab), // For the location field.
      canGoBack: tab.browser.canGoBack, // Turns the Back button on.
      canGoForward: tab.browser.canGoForward, // Turns the Forward button on.
      loading: tab.loading, // Moves the comets.
      progress: tab.progress, // Moves the bar.
      security: tab.security, // Draws the padlock.
      status: tab.status, // Fills the status bar.
      zoom: tab.browser.fullZoom, // Shown when it is not 100 percent.
    });
  },

  // The address to show, which is empty for Mariner's own pages.
  displayAddress(tab) {
    const address = tab.browser.currentURI?.spec ?? ""; // Gecko's idea of it.
    const isInternal = address === "about:blank" || address.startsWith("resource://mariner-home/"); // The start page and empty tabs.
    return isInternal ? "" : address; // An empty field invites typing.
  },

  // Receives Gecko's news about links under the pointer.
  hoverListener: {
    QueryInterface: ChromeUtils.generateQI(["nsIXULBrowserWindow"]), // Its interface.
    setOverLink: link => Mariner.post("hover", { link }), // Empty when the pointer leaves.
    // Shows an element's title text.
    showTooltip(x, y, text, direction) {
      const tooltip = document.getElementById("page-tooltip"); // The popup for it.
      tooltip.setAttribute("label", text); // Fill it.
      tooltip.style.direction = direction; // Right-to-left languages need this.
      tooltip.openPopupAtScreen(x, y, false, null); // Place it.
    },
    hideTooltip: () => document.getElementById("page-tooltip").hidePopup(), // Remove it.
    onBeforeLinkTraversal: target => target, // Links go where they say.
  },

  // Receives pages that want a tab of their own.
  windowOpener: {
    QueryInterface: ChromeUtils.generateQI(["nsIBrowserDOMWindow"]), // Its interface.
    // A script called window.open(), and Gecko fills the tab itself.
    createContentWindow(uri, info, where, flags, principal) {
      return Mariner.openFor(uri, info, where, flags, principal, false); // An empty tab.
    },
    // A link asked for a new tab.
    openURI(uri, info, where, flags, principal) {
      return Mariner.openFor(uri, info, where, flags, principal, true); // A tab that loads.
    },
    // The same two, for callers that want the element instead of its context.
    createContentWindowInFrame(uri, params, where) {
      return Mariner.openInFrame(uri, params, where, false); // An empty tab.
    },
    // See above.
    openURIInFrame(uri, params, where) {
      return Mariner.openInFrame(uri, params, where, true); // A tab that loads.
    },
    canClose: () => true, // Each tab is asked separately.
    // How many tabs there are.
    get tabCount() {
      return Mariner.tabs.length; // Gecko uses this to decide what a script may close.
    },
  },

  // Opens a page for a link or a script, and returns its context.
  openFor(uri, info, where, flags, principal, load) {
    // window.print() uses this way too.
    if (where === Ci.nsIBrowserDOMWindow.OPEN_PRINT_BROWSER) {
      return PrintUtils.handleStaticCloneCreatedForPrint(info)?.browsingContext ?? null; // Holds the printed copy.
    }
    const after = info?.parent?.top?.embedderElement ?? null; // The tab it came from.
    return this.newTab({ url: uri?.spec ?? "", triggeringPrincipal: principal ?? SYSTEM, openWindowInfo: info, load, after }).browser.browsingContext; // Gecko continues with this.
  },

  // Opens a page for a link or a script, and returns its element.
  openInFrame(uri, params, where, load) {
    // window.print() uses this way too.
    if (where === Ci.nsIBrowserDOMWindow.OPEN_PRINT_BROWSER) {
      return PrintUtils.handleStaticCloneCreatedForPrint(params.openWindowInfo); // Holds the printed copy.
    }
    const options = { // How the new page should load.
      url: uri?.spec ?? "", // Where to go.
      triggeringPrincipal: params.triggeringPrincipal ?? SYSTEM, // On whose behalf.
      openWindowInfo: params.openWindowInfo, // The link to the opener.
      background: where === Ci.nsIBrowserDOMWindow.OPEN_NEWTAB_BACKGROUND, // Command-click asks for this.
      after: params.openerBrowser ?? null, // The tab it came from.
      load, // Whether to fetch the page.
    };
    return this.newTab(options).browser; // Gecko continues with this.
  },

  // ---- Bookmarks, history and downloads ----

  bookmarkEvents: ["bookmark-added", "bookmark-removed", "bookmark-title-changed", "bookmark-url-changed", "bookmark-moved"], // News that matters.

  // Follows everything that the Library shows.
  watchLibrary() {
    this.onBookmarks = () => this.postBookmarks(); // Kept, so that stop() can remove it.
    lazy.PlacesUtils.observers.addListener(this.bookmarkEvents, this.onBookmarks); // Every window hears of every change.
    this.postBookmarks(); // The first list.
    this.watchDownloads(); // The other list.
  },

  // Sends the bookmarks to Swift.
  async postBookmarks() {
    const items = []; // The list to send.
    // Asks the database for one folder.
    await lazy.PlacesUtils.bookmarks.fetch({ parentGuid: lazy.PlacesUtils.bookmarks.toolbarGuid }, item => {
      items.push({ id: item.guid, title: item.title || item.url.href, url: item.url?.href ?? "", index: item.index }); // Only what Swift needs.
    });
    items.sort((a, b) => a.index - b.index); // The user's own order.
    this.post("bookmarks", { items: items.filter(item => item.url) }); // Folders have no address and are left out.
  },

  // Follows the downloads.
  async watchDownloads() {
    const list = await lazy.Downloads.getList(this.isPrivate ? lazy.Downloads.PRIVATE : lazy.Downloads.PUBLIC); // Private ones stay apart.
    this.downloadView = { // Gecko calls these for each download.
      onDownloadAdded: download => this.downloadChanged(download), // A new one.
      onDownloadChanged: download => this.downloadChanged(download), // Progress.
      onDownloadRemoved: download => this.downloadRemoved(download), // Taken off the list.
    };
    this.downloadList = list; // Kept, so that stop() can let go.
    await list.addView(this.downloadView); // Reports the existing ones at once.
  },

  // Takes note of a download's state.
  downloadChanged(download) {
    let id = [...this.downloads].find(([, other]) => other === download)?.[0]; // Its number, if it has one.
    // A new download needs a number.
    if (!id) {
      id = Services.uuid.generateUUID().toString(); // Never used twice.
      this.downloads.set(id, download); // Swift knows it by this.
    }
    const state = download.succeeded ? "done" : download.error ? "failed" : download.canceled ? "canceled" : "active"; // One word is enough.
    this.post("download", { // One line of the Library.
      id, // Its number.
      name: PathUtils.filename(download.target.path), // The file's name.
      path: download.target.path, // Where it is.
      url: download.source.url, // Where it came from.
      state, // The word chosen above.
      progress: download.hasProgress ? download.progress / 100 : -1, // Minus one means unknown.
      bytes: download.currentBytes, // How much has arrived.
      started: download.startTime?.getTime() ?? 0, // Sorts the list.
    });
  },

  // Takes note of a download that was taken off the list.
  downloadRemoved(download) {
    const id = [...this.downloads].find(([, other]) => other === download)?.[0]; // Its number.
    this.downloads.delete(id); // Forget it.
    this.post("downloadRemoved", { id }); // Swift forgets it too.
  },

  // Looks in the history.
  async searchHistory(words, limit) {
    const database = await lazy.PlacesUtils.promiseDBConnection(); // For reading only.
    const conditions = words.map((word, i) => `(h.url LIKE :w${i} ESCAPE '/' OR h.title LIKE :w${i} ESCAPE '/')`); // Every word must occur.
    const values = { limit }; // The values for the query below.
    words.forEach((word, i) => (values[`w${i}`] = `%${word.replace(/[/%_]/g, "/$&")}%`)); // Signs with a meaning in SQL are made harmless.
    const order = words.length ? "h.frecency DESC" : "h.last_visit_date DESC"; // Favourites first, or newest first.
    const rows = await database.executeCached( // Ask the database.
      // The query looks at every visited page that Firefox would show as well.
      `SELECT h.url, h.title, h.last_visit_date AS visited FROM moz_places h
       WHERE h.hidden = 0 AND h.last_visit_date NOTNULL ${conditions.map(condition => `AND ${condition}`).join(" ")}
       ORDER BY ${order} LIMIT :limit`, // Only the fixed parts are pasted in; the words go in as values.
      values, // Filled in by the database itself.
    );
    return rows.map(row => ({ // One plain object for each page.
      url: row.getResultByName("url"), // The address.
      title: row.getResultByName("title") || "", // The title, if it had one.
      visited: row.getResultByName("visited") / 1000, // Microseconds become milliseconds.
    }));
  },

  // Watches the search inside a page.
  findListener: {
    // A match was found, or not.
    onFindResult: result => Mariner.post("found", { missing: result.result === Ci.nsITypeAheadFind.FIND_NOTFOUND }), // Turns the field red.
    // The matches were counted.
    onMatchesCountResult: result => Mariner.post("matches", { current: result.current, total: result.total }), // "3 of 12".
    onHighlightFinished() {}, // Not needed.
    onCurrentSelection() {}, // Not needed.
  },

  // ---- Swift's orders, by name ----

  actions: {
    // Opens a tab.
    newTab({ url, background }) {
      this.newTab({ url: url || lazy.MarinerStartup.homePage, background }); // The start page if nothing else is asked.
    },
    // Opens several tabs, for example those of the last session.
    openTabs({ urls, selected }) {
      urls.forEach(url => this.newTab({ url: url || lazy.MarinerStartup.homePage, background: true })); // In the same order.
      this.select(this.tabs[selected] ?? this.tabs[0]); // The one that was in front.
    },
    // Closes a tab.
    closeTab({ id }) {
      return this.close(this.tabById(id)); // Asks the page first.
    },
    // Brings a tab to the front.
    selectTab({ id }) {
      const tab = this.tabById(id); // It may be gone.
      // Only an existing tab can come to the front.
      if (tab) {
        this.select(tab); // Show it.
      }
    },
    // Moves a tab along the strip.
    moveTab({ id, index }) {
      const from = this.tabs.findIndex(tab => tab.id === id); // Its place now.
      // It may be gone.
      if (from >= 0) {
        this.tabs.splice(index, 0, ...this.tabs.splice(from, 1)); // Out of one place, into the other.
        this.postTabs(); // Swift redraws the strip.
      }
    },
    // Opens the tab that was closed last.
    reopenTab() {
      const url = this.closed.pop(); // The newest one.
      // There may be none.
      if (url) {
        this.newTab({ url }); // Back again.
      }
    },
    // Opens a window.
    newWindow({ isPrivate, url }) {
      lazy.MarinerStartup.openWindow({ isPrivate, addresses: url ? [url] : [] }); // Private or not.
    },
    // Closes the window.
    async closeWindow() {
      // Only if no page objects.
      if (await this.mayClose()) {
        window.close(); // Runs stop().
      }
    },
    // Ends Mariner.
    async quit() {
      // Every window has a say.
      for (const other of Services.wm.getEnumerator("navigator:browser")) {
        // One objection is enough.
        if (!(await other.Mariner.mayClose())) {
          other.focus(); // Show who objected.
          return; // Stay open.
        }
      }
      Services.startup.quit(Ci.nsIAppStartup.eForceQuit); // Everybody was asked, so nothing may stop it now.
    },
    // Goes to an address.
    navigate({ url }) {
      this.load(this.selected, url); // In the front tab.
      this.selected.browser.focus(); // Typing goes to the page again.
    },
    // Shows the start page.
    home({ url }) {
      this.load(this.selected, url || lazy.MarinerStartup.homePage); // The user's own, or the bundled one.
    },
    // One page back.
    back() {
      this.selected.browser.goBack(); // Does nothing on the first page.
    },
    // One page forward.
    forward() {
      this.selected.browser.goForward(); // Does nothing on the last page.
    },
    // Loads the page again.
    reload({ hard }) {
      const { LOAD_FLAGS_NONE, LOAD_FLAGS_BYPASS_CACHE, LOAD_FLAGS_BYPASS_PROXY } = Ci.nsIWebNavigation; // Short names.
      this.selected.browser.reloadWithFlags(hard ? LOAD_FLAGS_BYPASS_CACHE | LOAD_FLAGS_BYPASS_PROXY : LOAD_FLAGS_NONE); // Hard means: fetch everything anew.
    },
    // Stops loading.
    stop() {
      this.selected.browser.stop(); // Keeps what has arrived.
    },
    // Gives the keyboard back to the page.
    focusPage() {
      this.selected?.browser.focus(); // After Escape in the location field.
    },
    // Changes the size of the page.
    zoom({ step }) {
      const steps = [0.3, 0.5, 0.67, 0.8, 0.9, 1, 1.1, 1.2, 1.33, 1.5, 1.7, 2, 2.4, 3, 4, 5]; // Firefox's own scale.
      const browser = this.selected.browser; // The page in front.
      const now = steps.reduce((best, size, i) => (Math.abs(size - browser.fullZoom) < Math.abs(steps[best] - browser.fullZoom) ? i : best), 0); // The nearest step.
      browser.fullZoom = step ? steps[Math.max(0, Math.min(steps.length - 1, now + step))] : 1; // Zero means: back to normal.
      this.postPage(); // Swift shows the new size.
    },
    // Prints the page.
    print() {
      PrintUtils.startPrintWindow(this.selected.browser.browsingContext); // With the Mac's own dialog.
    },
    // Shows the page's source text.
    viewSource() {
      this.newTab({ url: `view-source:${this.selected.browser.currentURI.spec}`, after: this.selected.browser }); // In a tab beside it.
    },
    // Runs an editing command in the page.
    edit({ command }) {
      const controller = document.commandDispatcher.getControllerForCommand(command); // Whoever can do it now.
      // Copy, for example, is off when nothing is marked.
      if (controller?.isCommandEnabled(command)) {
        controller.doCommand(command); // Do it.
      }
    },
    // Searches inside the page.
    find({ text, again, backwards }) {
      const { finder } = this.selected.browser; // Gecko's search tool for this page.
      finder.removeResultListener(this.findListener); // Never listen twice.
      finder.addResultListener(this.findListener); // Hear the results.
      // The next match, or a new search.
      if (again) {
        finder.findAgain(text, backwards, false, false); // Up or down.
      } else { // The text is new.
        finder.fastFind(text, false, false); // From the top of what is visible.
        finder.highlight(!!text, text, false); // Marks every match.
      }
      finder.requestMatchesCount(text, { limit: 1000 }); // More than that takes too long.
    },
    // Ends the search.
    endFind() {
      const { finder } = this.selected.browser; // The same tool.
      finder.highlight(false, "", false); // Removes the marks.
      finder.removeResultListener(this.findListener); // Stops listening.
      finder.focusContent(); // Typing goes to the page again.
    },
    // Suggests pages while the user types.
    async suggest({ text, token }) {
      const words = text.trim().split(/\s+/).filter(Boolean).slice(0, 6); // Six words are plenty.
      const items = words.length ? await this.searchHistory(words, 7) : []; // Seven lines fit nicely.
      this.post("suggestions", { token, items }); // The token tells Swift which text this answers.
    },
    // Lists the history.
    async history({ text }) {
      const words = text.trim().split(/\s+/).filter(Boolean).slice(0, 6); // An empty text lists everything.
      this.post("history", { items: await this.searchHistory(words, 500) }); // The newest 500.
    },
    // Forgets one page.
    async forgetPage({ url, text }) {
      await lazy.PlacesUtils.history.remove(url); // Out of the database.
      await this.actions.history.call(this, { text }); // Send the shorter list.
    },
    // Clears what sites left behind.
    async clearData({ history, cookies, cache }) {
      const flags = Ci.nsIClearDataService; // A short name.
      const kinds = [ // What to delete.
        history ? flags.CLEAR_HISTORY : 0, // Visited pages.
        cookies ? flags.CLEAR_COOKIES_AND_SITE_DATA : 0, // Signs the user out everywhere.
        cache ? flags.CLEAR_ALL_CACHES : 0, // Stored copies of files.
      ].reduce((all, kind) => all | kind, 0); // One number for all of them.
      await new Promise(resolve => Services.clearData.deleteData(kinds, resolve)); // Wait until it is really gone.
      this.closed = history ? [] : this.closed; // Closed tabs are history as well.
      this.post("dataCleared"); // Swift says so.
    },
    // Adds a bookmark, or removes it if it exists.
    async toggleBookmark({ url, title }) {
      const { bookmarks } = lazy.PlacesUtils; // A short name.
      const existing = []; // Bookmarks with this address.
      await bookmarks.fetch({ url }, item => existing.push(item)); // There can be several.
      // Remove them all, or add one.
      if (existing.length) {
        await Promise.all(existing.map(item => bookmarks.remove(item))); // The news reaches Swift by itself.
      } else { // It is not a bookmark yet.
        await bookmarks.insert({ parentGuid: bookmarks.toolbarGuid, url, title }); // At the end of the toolbar.
      }
    },
    // Removes one bookmark.
    removeBookmark({ id }) {
      return lazy.PlacesUtils.bookmarks.remove(id); // The news reaches Swift by itself.
    },
    // Renames one bookmark.
    renameBookmark({ id, title }) {
      return lazy.PlacesUtils.bookmarks.update({ guid: id, title }); // The news reaches Swift by itself.
    },
    // Does something with a download.
    async download({ id, command }) {
      const download = this.downloads.get(id); // The one that Swift means.
      // It may have been removed.
      if (!download) {
        return; // Nothing to do.
      }
      // Choose by the button that was pressed.
      switch (command) {
        case "cancel": // Stop it.
          await download.cancel(); // Removes the half-finished file.
          break; // Done.
        case "retry": // Try once more.
          await download.start(); // From the beginning.
          break; // Done.
        case "remove": // Take it off the list.
          await this.downloadList.remove(download); // The file itself stays.
          break; // Done.
      }
    },
    // Saves a link or a picture as a file.
    async saveFile({ url }) {
      const folder = await lazy.Downloads.getPreferredDownloadsDirectory(); // The Downloads folder.
      const raw = decodeURIComponent(new URL(url).pathname.split("/").pop() || "") || "download"; // The last part of the address.
      const name = raw.replace(/[/:\\]/g, "-").replace(/^\.+/, "").slice(0, 120) || "download"; // No tricks with folders or hidden files.
      const target = await IOUtils.createUniqueFile(folder, name); // Never overwrites anything.
      const download = await lazy.Downloads.createDownload({ // Describe the download.
        source: { url, isPrivate: this.isPrivate, loadingPrincipal: this.selected.browser.contentPrincipal, cookieJarSettings: this.selected.browser.cookieJarSettings }, // Fetched as the page would.
        target, // Where it goes.
      });
      await this.downloadList.add(download); // Shows it in the list.
      await download.start().catch(() => {}); // The list shows a failure by itself.
    },
    // Copies a picture's address or any other text.
    copyText({ text }) {
      Cc["@mozilla.org/widget/clipboardhelper;1"].getService(Ci.nsIClipboardHelper).copyString(text); // To the Mac's clipboard.
    },
    // Changes one of the few engine settings that Swift offers.
    setPreference({ name, value }) {
      const allowed = ["privacy.trackingprotection.enabled", "dom.security.https_only_mode", "javascript.enabled"]; // Nothing else.
      // Anything else is a bug.
      if (allowed.includes(name)) {
        Services.prefs.setBoolPref(name, value); // Takes effect at once.
      }
    },
    // Makes room for the Swift bars.
    insets({ top, bottom }) {
      const { style } = document.documentElement; // The window's own style.
      style.setProperty("--inset-top", `${top}px`); // Read by navigator.css.
      style.setProperty("--inset-bottom", `${bottom}px`); // Read by navigator.css.
    },
    // Leaves full screen.
    exitFullscreen() {
      document.exitFullscreen().catch(() => {}); // It may be leaving already.
    },
    // Brings the answer to a sheet.
    answer(reply) {
      this.answer(reply); // Continues the code that waited.
    },
  },
};

// Gecko's printing code expects this helper to exist in the window.
var { XPCOMUtils } = ChromeUtils.importESModule("resource://gre/modules/XPCOMUtils.sys.mjs");
// Gecko's printing code, which this file calls above.
Services.scriptloader.loadSubScript("chrome://global/content/printUtils.js", window);
// The few names that Gecko's shared code expects to find in a browser window.
var gBrowser = {
  // The page in front.
  get selectedBrowser() {
    return Mariner.selected?.browser; // Missing only while the window opens or closes.
  },
  // The front tab, in the shape that Gecko expects.
  get selectedTab() {
    return { linkedBrowser: this.selectedBrowser }; // Only this property is read.
  },
  // The address of the page in front.
  get currentURI() {
    return this.selectedBrowser?.currentURI; // Gecko's own address object.
  },
  // All tabs, in the shape that Gecko expects.
  get tabs() {
    return Mariner.tabs.map(tab => ({ linkedBrowser: tab.browser })); // Only this property is read.
  },
  // All pages.
  get browsers() {
    return Mariner.tabs.map(tab => tab.browser); // In the order of the strip.
  },
  // The tab for a page.
  getTabForBrowser(browser) {
    return Mariner.tabOf(browser) ? { linkedBrowser: browser } : null; // Null if it is closed.
  },
};
// Lets the actors find this object.
window.Mariner = Mariner;
// Start as soon as the document is complete.
window.addEventListener("load", () => Mariner.start(), { once: true });
// Say goodbye before the window goes.
window.addEventListener("unload", () => Mariner.stop(), { once: true });
// The red button closes every tab, so every page gets its say.
window.addEventListener("close", event => {
  event.preventDefault(); // Not yet.
  Mariner.actions.closeWindow.call(Mariner); // Asks each page, then closes.
});
