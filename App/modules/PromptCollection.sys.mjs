// Gecko imports this module by name to ask its two built-in questions about a page.
export class PromptCollection {
  // Lets Gecko ask this object for its interface.
  QueryInterface = ChromeUtils.generateQI(["nsIPromptCollection"]);

  // Asks before a form is sent for a second time.
  confirmRepost(context) {
    // The standard dialog is used, because Gecko needs the answer at once.
    return Services.prompt.confirmBC(
      context, // The page that is being reloaded.
      Ci.nsIPromptService.MODAL_TYPE_WINDOW, // A dialog attached to the window.
      "Send the form again?", // The title.
      "To show this page, Mariner has to send the same form again. That can repeat an order or a payment.", // The risk.
    );
  }

  // Asks before leaving a page that says it has unsaved work.
  async asyncBeforeUnloadCheck(context) {
    // The window that shows the page.
    const window = context.top.embedderElement?.documentGlobal;
    // Without a window there is nobody to ask, so leaving is fine.
    if (!window?.Mariner) {
      // True means "yes, leave".
      return true;
    }
    // Ask with a native sheet.
    const answer = await window.Mariner.ask({
      title: "Leave this page?", // The title.
      text: "Changes you made may not be saved.", // The risk.
      buttons: ["Leave", "Stay"], // The first one is the default.
    });
    // Leave only on a clear yes.
    return answer.button === 0;
  }
}
