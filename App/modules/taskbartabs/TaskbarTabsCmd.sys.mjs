// Gecko's list of launch handlers names this module, which Firefox uses for a feature that Mariner lacks.
export class CommandLineHandler {
  // Declares the one interface that Gecko asks for.
  QueryInterface = ChromeUtils.generateQI(["nsICommandLineHandler"]);
  // Leaves every command line alone.
  handle() {}
  // Text for "--help": there is nothing to add.
  helpInfo = "";
}
