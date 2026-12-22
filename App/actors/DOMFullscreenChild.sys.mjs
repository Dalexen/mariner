// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy was not distributed with this file, get one at https://mozilla.org/MPL/2.0/.
// Shortened from Firefox's file of the same name: the page's side of the full screen handshake.
export class DOMFullscreenChild extends JSWindowActorChild {
  // Messages from the window.
  receiveMessage({ name, data }) {
    // The page's window; it can be missing while the page is closing.
    const window = this.contentWindow;
    // Gecko's low-level controls for that window.
    const utils = window?.windowUtils;
    // Choose by the kind of message.
    switch (name) {
      case "DOMFullscreen:Entered": // The window now fills the screen.
        this.enter(utils, data.remoteFrameBC); // The page follows.
        break; // Done.
      case "DOMFullscreen:CleanUp": // The window has left full screen.
        this.leave(utils, !!data.remoteFrameBC); // The page follows.
        break; // Done.
      case "DOMFullscreen:Painted": // The window has drawn its new shape.
        Services.obs.notifyObservers(window, "fullscreen-painted"); // Gecko waits for this signal.
        break; // Done.
    }
  }

  // Makes the page's element fill the page.
  enter(utils, frameContext) {
    // Without a window there is nothing to enlarge.
    if (!utils) {
      this.sendAsyncMessage("DOMFullscreen:Exit"); // Tell the window to go back.
    } else if (frameContext) { // A frame asked, not the page itself.
      // The request came from a frame inside this page.
      const frame = frameContext.embedderElement;
      // The frame may have been removed meanwhile.
      if (!frame) {
        this.sendAsyncMessage("DOMFullscreen:Exit"); // Tell the window to go back.
        return; // Nothing more to do.
      }
      // This page only makes room; the frame did the asking.
      this.isMiddleFrame = true;
      // Enlarge the frame.
      utils.remoteFrameFullscreenChanged(frame);
    } else { // The page itself asked.
      // Remember the current picture, to notice the next one.
      this.waitForPaint(utils);
      // Carry out the page's request.
      if (!utils.handleFullscreenRequests() && !this.document.fullscreenElement) {
        this.sendAsyncMessage("DOMFullscreen:Exit"); // There was no request after all.
      }
    }
  }

  // Shrinks the page's element back to its place.
  leave(utils, isMiddleFrame) {
    // Is anything still enlarged?
    if (this.document?.fullscreenElement) {
      this.isMiddleFrame = isMiddleFrame; // Decides who reports back.
      // Only the page that asked waits for the next picture.
      if (utils && !isMiddleFrame) {
        this.waitForPaint(utils); // See below.
      }
      utils?.exitFullscreen(); // Shrink it.
    } else { // Nothing is enlarged any more.
      // Already back in place, so report at once.
      this.sendAsyncMessage(isMiddleFrame ? "DOMFullscreen:Exited" : "DOMFullscreen:Painted");
    }
  }

  // Notes that the next finished picture must be reported.
  waitForPaint(utils) {
    this.mustReportPaint = true; // Read by handleEvent.
    this.lastPicture = utils.lastTransactionId; // Pictures up to this one are old.
  }

  // Events from the page.
  handleEvent(event) {
    // Choose by the kind of event.
    switch (event.type) {
      case "MozDOMFullscreen:Request": // The page wants to fill the screen.
      case "MozDOMFullscreen:NewOrigin": // Another site took over.
      case "MozDOMFullscreen:Exit": // The page wants out.
        this.sendAsyncMessage(event.type.replace("Moz", "")); // Pass it on under the same name.
        break; // Done.
      case "MozDOMFullscreen:Entered": // The element has grown.
      case "MozDOMFullscreen:Exited": // The element has shrunk.
        this.changed(event.type); // Handled below.
        break; // Done.
      case "MozAfterPaint": // A picture was finished.
        // Is it newer than the change?
        if (event.transactionId > this.lastPicture) {
          this.paintTarget.removeEventListener("MozAfterPaint", this); // Once is enough.
          this.paintTarget = null; // Forget the window.
          this.sendAsyncMessage("DOMFullscreen:Painted"); // The window may continue.
        }
        break; // Done.
    }
  }

  // Reacts to a finished change of size.
  changed(type) {
    // A page that only made room passes the news on.
    if (this.isMiddleFrame) {
      this.isMiddleFrame = false; // The job is done.
      this.sendAsyncMessage(type.replace("Moz", "")); // The window tells the next frame.
      return; // The frame does the rest.
    }
    // Watch for the first picture in the new size.
    if (this.mustReportPaint) {
      this.mustReportPaint = false; // Ask only once.
      this.paintTarget = this.contentWindow.windowRoot; // Where Gecko announces pictures.
      this.paintTarget.addEventListener("MozAfterPaint", this); // Handled above.
    }
    // If nothing is enlarged, make sure the window agrees.
    if (!this.document?.fullscreenElement) {
      this.sendAsyncMessage("DOMFullscreen:Exit"); // Harmless if it already does.
    }
  }
}
