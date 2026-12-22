"use strict"; // Turns silent mistakes into errors.

/* global ctypes */
// A worker that waits for Swift's orders, so that the window itself never has to wait.
onmessage = ({ data: { program, handle } }) => {
  const library = ctypes.open(program); // The Swift program.
  const next = library.declare("mariner_next_order", ctypes.default_abi, ctypes.char.ptr, ctypes.char.ptr); // Returns when there is an order.
  // Go on until Swift says that the window is gone.
  for (let order; !(order = next(handle)).isNull(); ) {
    postMessage(order.readString()); // Copies the text and wakes the window.
  }
  close(); // Ends this thread.
};
