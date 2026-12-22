// Gecko reports every change of a page's form fields and scroll position to a module with this name.
// Mariner restores addresses only, so it needs none of these reports, but the module has to exist.
export class SessionStoreFunctions {
  // Lets Gecko ask this object for its interface.
  QueryInterface = ChromeUtils.generateQI(["nsISessionStoreFunctions"]);

  // Receives form fields and scroll positions, and keeps nothing.
  UpdateSessionStore() {}

  // Receives a page's stored data, and keeps nothing.
  UpdateSessionStoreForStorage() {}
}
