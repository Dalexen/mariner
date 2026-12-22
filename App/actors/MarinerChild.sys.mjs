// Runs inside each page's own process and reports what the user does there.
export class MarinerChild extends JSWindowActorChild {
  // Gecko calls this for every event listed in MarinerStartup.
  handleEvent(event) {
    // Choose by the kind of event.
    switch (event.type) {
      case "DOMContentLoaded": // The page's structure is ready.
        this.reportIcon(); // So its icon can be found.
        break; // Done.
      case "contextmenu": // A right-click, or its keyboard twin.
        this.reportContextMenu(event); // Describe what was clicked.
        break; // Done.
      case "chromelinkclick": // A click that may mean "open in a new tab".
        this.reportLinkClick(event.sourceEvent); // The original click has the details.
        break; // Done.
    }
  }

  // Sends the address of the page's icon to the window.
  reportIcon() {
    // A frame's icon is of no interest.
    if (this.browsingContext.parent) {
      return; // Only whole pages have a tab.
    }
    // Every icon that the page offers.
    const links = [...this.document.querySelectorAll("link[rel~='icon' i][href]")];
    // Prefers a size near 32 pixels, which is sharp in a tab on a Retina display.
    const distance = link => Math.abs((parseInt(link.getAttribute("sizes"), 10) || 16) - 32);
    // The best offer comes first.
    links.sort((a, b) => distance(a) - distance(b));
    // Its address, if there is one.
    let href = links[0]?.href;
    // Plain web pages without a link often still have the classic file.
    if (!href && /^https?:$/.test(this.document.location?.protocol)) {
      href = new URL("/favicon.ico", this.document.location.href).href; // The classic place.
    }
    // Tell the window, which fetches the picture.
    if (href) {
      this.sendAsyncMessage("Mariner:Icon", { href }); // Only the address travels.
    }
  }

  // Describes the thing under the pointer, so that Swift can build a menu for it.
  reportContextMenu(event) {
    // The page chose to show a menu of its own.
    if (event.defaultPrevented) {
      return; // Respect that.
    }
    // The innermost element, even inside a web component.
    const target = event.composedTarget;
    // The nearest link around it.
    const link = target.closest?.("a[href], area[href]");
    // The picture, when the element is one.
    const image = target.localName === "img" ? target.currentSrc || target.src : "";
    // The film or sound, when the element is one.
    const media = ["video", "audio"].includes(target.localName) ? target.currentSrc : "";
    // Whether the element takes typing.
    const editable = target.isContentEditable || (["input", "textarea"].includes(target.localName) && !target.readOnly);
    // The text that the user has marked; long marks are cut to keep the message small.
    const selection = String(this.contentWindow.getSelection() ?? "").trim().slice(0, 2000);
    // Send plain facts, never objects from the page.
    this.sendAsyncMessage("Mariner:ContextMenu", {
      x: event.screenX, // Where to show the menu, from the screen's left edge.
      y: event.screenY, // And from its top edge.
      link: link?.href?.baseVal ?? link?.href ?? "", // Links in SVG pictures keep the address in baseVal.
      linkText: link?.textContent?.trim().slice(0, 200) ?? "", // A name for a bookmark.
      image, // The picture's address, or nothing.
      media, // The film's address, or nothing.
      editable: !!editable, // Decides whether Paste is offered.
      selection, // Decides whether Copy and Search are offered.
    });
  }

  // Opens a link in a new tab after a middle-click or a Command-click.
  reportLinkClick(event) {
    // A plain click follows the link in place, as usual.
    if (event.defaultPrevented || !(event.button === 1 || (event.button === 0 && event.metaKey))) {
      return; // Nothing special to do.
    }
    // The link that was clicked, wherever in it the pointer was.
    const link = event.composedTarget.closest?.("a[href], area[href]");
    // Only web links may open a tab this way; script links may not.
    if (!link || !/^https?:/i.test(link.href)) {
      return; // Leave it to the page.
    }
    // Stop the page from following the link as well.
    event.preventDefault();
    // Shift brings the new tab to the front.
    this.sendAsyncMessage("Mariner:OpenLink", { href: link.href, background: !event.shiftKey });
  }
}
