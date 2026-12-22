import Foundation // Supplies process handling.

// Hands the main thread to Gecko, which runs the app until the user quits.
exit(GeckoRuntime.run()) // Gecko's result becomes the program's result.
