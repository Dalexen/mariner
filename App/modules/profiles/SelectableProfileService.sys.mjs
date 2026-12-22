// Gecko's shared code imports this module by name; Mariner has a single profile, so little is needed.
export const SelectableProfileService = {
  // Tells every caller that switching between profiles is not offered.
  isEnabled: false,
};
// Gecko also creates this launch handler from the same file.
export class CommandLineHandler {
  // Declares the one interface that Gecko asks for.
  QueryInterface = ChromeUtils.generateQI(["nsICommandLineHandler"]);
  // Leaves every command line alone.
  handle() {}
  // Text for "--help": there is nothing to add.
  helpInfo = "";
}
