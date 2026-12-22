// Turns the dialogs that web pages open into native macOS sheets.
export class PromptParent extends JSWindowActorParent {
  // Gecko calls this when the page is gone, for example after its tab was closed.
  didDestroy() {
    // Take down a sheet that is still waiting for an answer.
    this.cancelOpenSheet?.();
  }

  // Gecko calls this for each dialog.
  async receiveMessage({ name, data: args }) {
    // The <browser> element that shows the page.
    const browser = this.browsingContext.top.embedderElement;
    // The window around it.
    const mariner = browser?.documentGlobal?.Mariner;
    // Only one kind of message is expected, and only for pages that are showing.
    if (name !== "Prompt:Open" || !mariner || !this.windowContext?.isActiveInTab) {
      return undefined; // Gecko treats this as "dismissed".
    }
    // The page's tab comes to the front, so that it is clear who is asking.
    mariner.selectBrowser(browser);
    // Show the sheet and wait.
    const answer = await mariner.ask(this.describe(args), cancel => (this.cancelOpenSheet = cancel));
    // The sheet is gone, so there is nothing left to cancel.
    this.cancelOpenSheet = null;
    // Report the answer in the form that Gecko expects.
    return this.translate(args, answer);
  }

  // Names the site that is asking, which the page itself cannot fake.
  source(args) {
    // Sign-in requests carry the server's address.
    if (args.authOrigin) {
      return args.authOrigin; // It can differ from the page's own site.
    }
    // Pages without a proper host, such as local files, make this throw.
    try {
      return this.manager.documentPrincipal.host || "This page"; // The usual case.
    } catch { // The address has no host.
      return "This page"; // A neutral name.
    }
  }

  // Describes the sheet for Swift.
  describe(args) {
    // What the sheet's text fields should be, by the kind of dialog.
    const fields = {
      prompt: [{ name: "value", label: "", value: args.value ?? "", secure: false }], // One line of text.
      promptPassword: [{ name: "pass", label: "Password", value: "", secure: true }], // One hidden line.
      promptUserAndPass: [ // A name and a password.
        { name: "user", label: "User name", value: args.user ?? "", secure: false }, // The name.
        { name: "pass", label: "Password", value: "", secure: true }, // The password.
      ],
    };
    // Dialogs with their own button names list them; empty places are skipped.
    const custom = [args.button0Label, args.button1Label, args.button2Label].filter(Boolean);
    // An alert has nothing to decide, so it has one button.
    const standard = args.promptType.startsWith("alert") ? ["OK"] : ["OK", "Cancel"];
    // Put it all together.
    return {
      title: `${this.source(args)} says`, // The true source, not the page's own claim.
      text: String(args.text ?? "").slice(0, 4000), // Very long texts would push the buttons off the screen.
      buttons: custom.length ? custom : standard, // What the user can choose.
      fields: fields[args.promptType] ?? [], // What the user can type.
      checkLabel: args.checkLabel ?? "", // An extra tick box, if any.
      checked: !!args.checked, // Whether it starts ticked.
      warning: args.isInsecureAuth ? "This connection is not secure, so others could read what you type." : "", // Plain HTTP.
    };
  }

  // Turns Swift's answer into Gecko's.
  translate(args, answer) {
    // Everything the dialog was opened with goes back too.
    return {
      ...args, // The original values.
      ok: answer.button === 0, // The first button always means yes.
      buttonNumClicked: Math.max(answer.button, answer.button < 0 ? 1 : 0), // A dismissed sheet counts as the second button.
      checked: !!answer.checked, // The tick box.
      value: answer.values?.value ?? args.value, // The typed text.
      user: answer.values?.user ?? args.user, // The typed name.
      pass: answer.values?.pass ?? args.pass, // The typed password.
    };
  }
}
