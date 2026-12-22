// The trusted half of the page helper: it passes a page's reports on to its window.
export class MarinerParent extends JSWindowActorParent {
  // Gecko calls this for each message from MarinerChild.
  receiveMessage({ name, data }) {
    // The <browser> element that shows the page.
    const browser = this.browsingContext.top.embedderElement;
    // The window around it.
    const mariner = browser?.documentGlobal?.Mariner;
    // The tab may have been closed in the meantime.
    if (!mariner) {
      return; // Nobody is listening any more.
    }
    // Choose by the kind of message.
    switch (name) {
      case "Mariner:Icon": // The page has an icon.
        mariner.loadIcon(browser, data.href, this.manager.documentPrincipal); // Fetched with the page's own rights.
        break; // Done.
      case "Mariner:ContextMenu": // The user right-clicked.
        mariner.post("contextMenu", { ...data, page: browser.currentURI.spec }); // Swift draws the menu.
        break; // Done.
      case "Mariner:OpenLink": // A link should open in a new tab.
        this.openLink(mariner, browser, data); // Checked first, below.
        break; // Done.
    }
  }

  // Opens a tab for a page, with no more rights than that page has.
  openLink(mariner, browser, { href, background }) {
    // The site that the click came from.
    const principal = this.manager.documentPrincipal;
    // Throws if that site may not link to this address, for example a local file.
    Services.scriptSecurityManager.checkLoadURIStrWithPrincipal(principal, href, Ci.nsIScriptSecurityManager.STANDARD);
    // Open it beside the tab it came from.
    mariner.newTab({ url: href, background, after: browser, triggeringPrincipal: principal });
  }
}
