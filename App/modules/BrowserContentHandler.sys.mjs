// Gecko starts this module by name to turn command lines, and links from other apps, into windows.
import { MarinerStartup } from "resource:///modules/MarinerStartup.sys.mjs";

// Collects every address that a command line carries.
function addressesFrom(commandLine) {
  // The addresses found so far.
  const found = [];
  // "-url address" is how macOS hands over a link that was clicked in another app.
  for (let next; (next = commandLine.handleFlagWithParam("url", false)); ) {
    // resolveURI also understands relative file paths.
    found.push(commandLine.resolveURI(next).spec);
  }
  // Whatever is left and is not a flag counts as an address too.
  for (let i = 0; i < commandLine.length; i++) {
    // One word of the command line.
    const word = commandLine.getArgument(i);
    // Flags begin with a dash and belong to someone else.
    if (!word.startsWith("-")) {
      // Turn the word into a full address.
      found.push(commandLine.resolveURI(word).spec);
    }
  }
  // Only kinds of address that are safe to accept from outside the app.
  return found.filter(address => /^(https?|file):/i.test(address));
}

// Opens the addresses in the front window, or in a new window if there is none.
function openFromOutside(commandLine) {
  // Prepare the engine's services once, before the first window exists.
  MarinerStartup.start();
  // What the outside world asked for.
  const addresses = addressesFrom(commandLine);
  // The window to reuse, if any.
  const front = Services.wm.getMostRecentWindow("navigator:browser");
  // With both a window and addresses, tabs are friendlier than a new window.
  if (front?.Mariner && addresses.length) {
    // One tab for each address.
    addresses.forEach(address => front.Mariner.newTab({ url: address }));
    // Bring that window forward.
    front.focus();
  } else { // No window is open, or there is no address.
    // Otherwise open a window and let it fetch the addresses itself.
    MarinerStartup.openWindow({ addresses });
  }
}

// The first of two objects that Gecko creates from this file.
export function nsBrowserContentHandler() {}
// What that object can do.
nsBrowserContentHandler.prototype = {
  // Declares the interfaces that Gecko may ask for.
  QueryInterface: ChromeUtils.generateQI(["nsICommandLineHandler", "nsIBrowserHandler"]),
  // Only the second object opens windows, so this one leaves command lines alone.
  handle() {},
  // Text for "--help": there is nothing to add.
  helpInfo: "",
  // The page that a new window shows unless it is told otherwise.
  get defaultArgs() {
    // The bundled start page.
    return MarinerStartup.homePage;
  },
};

// The second object: Gecko calls it once every other handler has had its turn.
export function nsDefaultCommandLineHandler() {}
// What that object can do.
nsDefaultCommandLineHandler.prototype = {
  // Declares the one interface it has.
  QueryInterface: ChromeUtils.generateQI(["nsICommandLineHandler"]),
  // Runs at launch, when a link is opened from another app, and when the Dock icon is clicked.
  handle(commandLine) {
    // All the work happens in one place.
    openFromOutside(commandLine);
    // Stops Gecko from opening a window of its own as well.
    commandLine.preventDefault = true;
  },
  // Text for "--help": there is nothing to add.
  helpInfo: "",
};
