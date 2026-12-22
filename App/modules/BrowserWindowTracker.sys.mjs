// Gecko's shared code imports a module with this exact name to find browser windows.
export const BrowserWindowTracker = {
  // Returns the front browser window, or null when none is open.
  getTopWindow() {
    // The window mediator already knows which window was used last.
    return Services.wm.getMostRecentWindow("navigator:browser");
  },
  // Lists all open browser windows.
  get orderedWindows() {
    // An enumerator is awkward to use, so callers get a plain array.
    return [...Services.wm.getEnumerator("navigator:browser")];
  },
  // Finds the browser element with a certain number. Gecko asks this before it records a visit in the history.
  getBrowserById(browserId) {
    // Every window's tabs have to be searched.
    const tabs = this.orderedWindows.flatMap(window => window.Mariner?.tabs ?? []);
    // No match means that the tab was closed in the meantime.
    return tabs.find(tab => tab.browser.browserId === browserId)?.browser ?? null;
  },
};
