// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy was not distributed with this file, get one at https://mozilla.org/MPL/2.0/.
// Shortened from Firefox's file of the same name: the window's side of the full screen handshake.
export class DOMFullscreenParent extends JSWindowActorParent {
  // The next page to tell, remembered on the way in and used again on the way out.
  next = null;

  // Finds the window that shows this page.
  get window() {
    return this.browsingContext?.top.embedderElement?.documentGlobal; // Missing once the tab is closed.
  }

  // Finds the page that asked for full screen; all of a window's pages share this note.
  get origin() {
    return this.window?.browsingContext.fullscreenRequestOrigin?.get(); // Missing once that page is gone.
  }

  // Changes the shared note.
  set origin(actor) {
    // The window's own browsing context holds it.
    const holder = this.window?.browsingContext;
    // The window may be closing.
    if (holder) {
      holder.fullscreenRequestOrigin = actor ? Cu.getWeakReference(actor) : null; // Weak, so it keeps nothing alive.
    }
  }

  // Gecko calls this when the page is gone.
  didDestroy() {
    // Such a page must not leave the window stuck in full screen.
    const window = this.lastWindow;
    // Only the page that was enlarged matters.
    if (window && !window.closed && window.document.fullscreenElement) {
      window.document.exitFullscreen().catch(() => {}); // It may be leaving already.
    }
  }

  // Messages from the page.
  receiveMessage({ name }) {
    // The window around the page.
    const window = this.window;
    // The tab may have been closed.
    if (!window) {
      return; // Nothing to resize.
    }
    // Choose by the kind of message.
    switch (name) {
      case "DOMFullscreen:Request": // The page wants to fill the screen.
        this.origin = this; // Remember who asked.
        this.lastWindow = window; // Needed if the page disappears.
        window.addEventListener("MozDOMFullscreen:Entered", this, true); // Tells when the window has grown.
        window.addEventListener("MozDOMFullscreen:Exited", this, true); // Tells when it has shrunk.
        window.windowUtils.remoteFrameFullscreenChanged(this.browsingContext.top.embedderElement); // Grow it.
        break; // Done.
      case "DOMFullscreen:Entered": // A page around the asking frame has made room.
        this.enter(window); // Tell the next one.
        break; // Done.
      case "DOMFullscreen:Exit": // The page wants out.
        window.windowUtils.remoteFrameFullscreenReverted(); // Shrink the window.
        break; // Done.
      case "DOMFullscreen:Exited": // A page around the frame has shrunk.
        this.leave(window); // Tell the next one.
        break; // Done.
      case "DOMFullscreen:Painted": // The page has drawn its new shape.
        Services.obs.notifyObservers(window, "fullscreen-painted"); // Gecko waits for this signal.
        this.sendAsyncMessage("DOMFullscreen:Painted"); // The page's process waits for it as well.
        break; // Done.
    }
  }

  // Events from the window.
  handleEvent(event) {
    // The window that changed.
    const window = event.currentTarget;
    // Another page may have taken over since.
    if (this.origin !== this) {
      this.stopListening(window); // This page is no longer involved.
    } else if (event.type === "MozDOMFullscreen:Entered") { // This page is still in charge, and the window is ready.
      this.enter(window); // Now the page may grow.
    } else { // The window is back to normal.
      this.leave(window); // Now the page may shrink.
      this.stopListening(window); // The handshake is over.
    }
  }

  // Removes both listeners.
  stopListening(window) {
    window.removeEventListener("MozDOMFullscreen:Entered", this, true); // The first one.
    window.removeEventListener("MozDOMFullscreen:Exited", this, true); // The second one.
  }

  // Finds the page to tell next, from the outermost page towards the one that asked.
  recipient() {
    // Start at this page.
    let child = this.browsingContext;
    // And look at the page around it.
    let parent = child.parent;
    // Pages in the same process are resized together, so skip those.
    while (parent && parent.currentWindowGlobal?.osPid === child.currentWindowGlobal?.osPid) {
      child = parent; // Move outwards.
      parent = child.parent; // And look again.
    }
    // A page in another process has to make room first.
    if (parent?.currentWindowGlobal) {
      this.next = { actor: parent.currentWindowGlobal.getActor("DOMFullscreen"), frame: child }; // Tell it which frame.
    } else { // Every page around it is ready.
      this.next = { actor: this.origin, frame: null }; // No more pages around it: tell the one that asked.
    }
    // The page may be gone.
    return this.next.actor ? this.next : null;
  }

  // Grows the pages, one message at a time.
  enter(window) {
    // Who is next?
    const target = this.recipient();
    // Give up when the window is no longer full screen, or the page is gone.
    if (!target || !window.document.fullscreenElement) {
      window.setTimeout(() => window.document.exitFullscreen().catch(() => {}), 0); // Not from inside the event.
      return; // Nothing more to do.
    }
    target.actor.lastWindow = window; // Needed if that page disappears.
    target.actor.sendAsyncMessage("DOMFullscreen:Entered", { remoteFrameBC: target.frame }); // Tell it.
    // Once the asking page itself is told, the bars can go.
    if (!target.frame) {
      window.document.documentElement.setAttribute("inDOMFullscreen", "true"); // Removes the bars' room.
      window.Mariner.post("fullscreen", { on: true }); // Swift hides the bars.
    }
  }

  // Shrinks the pages, one message at a time.
  leave(window) {
    // The way back is the way in.
    const target = this.next ?? this.recipient();
    // The page may be gone, and then only the window needs care.
    target?.actor?.sendAsyncMessage("DOMFullscreen:CleanUp", { remoteFrameBC: target.frame });
    this.next = null; // Forget the way.
    window.document.documentElement.removeAttribute("inDOMFullscreen"); // Gives the bars their room back.
    window.Mariner.post("fullscreen", { on: false }); // Swift shows the bars.
  }
}
