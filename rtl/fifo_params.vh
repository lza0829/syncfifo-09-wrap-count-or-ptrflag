// Shared sizing for the synchronous queue stack.
`ifndef FIFO_PARAMS_VH
`define FIFO_PARAMS_VH
`define FIFO_DATA_W      8
`define FIFO_DEPTH       16
`define FIFO_ADDR_W      4
`define FIFO_AF_LEVEL    12
`define FIFO_AE_LEVEL    4
// 0 = count-top authority, 1 = wrap-pointer authority.
// Guarded so a build can flip the authority with -DFIFO_FULL_POLICY=1.
`ifndef FIFO_FULL_POLICY
`define FIFO_FULL_POLICY 0
`endif
`endif
