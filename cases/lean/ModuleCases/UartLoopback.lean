/-
  ModuleCases.UartLoopback
  `Module` 层次化子模块例化（Module Nesting）端到端集成验证：
  在顶层父模块 `uart_loopback : Module LoopbackIn LoopbackOut` 内，
  使用 `Module.instantiate` 与 `portWire`（底层调用 `assign`）同时例化两个复杂的独立子 `Module`：
  - `u_tx`（`ModuleCases.UartTx.uart_tx`）
  - `u_rx`（`ModuleCases.UartRx.uart_rx`）
  并通过内部串行线网 `serial_line : wire 1` 将 `u_tx.txd` 直连至 `u_rx.rxd`，验证父子模块在 `Module → Logic → Signal → Basic`
  全栈上的零状态泄漏组合与跨 93 个时钟周期的 8N1 真实字节环回传输！
-/
import ModuleCases.UartTx
import ModuleCases.UartRx

open Verilog05

namespace ModuleCases.UartLoopback

structure LoopbackIn where
  rst           : wire 1
  s_axis_tdata  : wire 8
  s_axis_tvalid : wire 1
  m_axis_tready : wire 1
  prescale      : wire 16

structure LoopbackOut where
  s_axis_tready : wire 1
  serial_line   : wire 1
  m_axis_tdata  : wire 8
  m_axis_tvalid : wire 1
  tx_busy       : wire 1
  rx_busy       : wire 1
  overrun_error : wire 1
  frame_error   : wire 1

/-- 顶层父模块 `uart_loopback`：无需暴露或手动拼装 `u_tx` 与 `u_rx` 的任何内部寄存器状态，直接通过 `Module.instantiate` 与 `portWire` 互连！ -/
def uart_loopback : Module LoopbackIn LoopbackOut :=
  Module.mk fun inp =>
    -- 例化子模块 1: uart_tx u_tx (...)
    let u_tx := Module.instantiate "u_tx" UartTx.uart_tx
      { rst           := portWire 1  .unsigned inp.rst
        s_axis_tdata  := portWire 8  .unsigned inp.s_axis_tdata
        s_axis_tvalid := portWire 1  .unsigned inp.s_axis_tvalid
        prescale      := portWire 16 .unsigned inp.prescale }

    -- 模块间内部连接线网: wire serial_line = u_tx.txd;
    let serial_line : wire 1 := assign u_tx.txd

    -- 例化子模块 2: uart_rx u_rx (.rxd(serial_line), ...)
    let u_rx := Module.instantiate "u_rx" UartRx.uart_rx
      { rst           := portWire 1  .unsigned inp.rst
        m_axis_tready := portWire 1  .unsigned inp.m_axis_tready
        rxd           := portWire 1  .unsigned serial_line
        prescale      := portWire 16 .unsigned inp.prescale }

    { s_axis_tready := assign u_tx.s_axis_tready
      serial_line   := serial_line
      m_axis_tdata  := assign u_rx.m_axis_tdata
      m_axis_tvalid := assign u_rx.m_axis_tvalid
      tx_busy       := assign u_tx.busy
      rx_busy       := assign u_rx.busy
      overrun_error := assign u_rx.overrun_error
      frame_error   := assign u_rx.frame_error }

-- 编译期端到端层次化信号流核验：第 0 拍复位，第 1..2 拍通过 AXI-Stream 注入 `0xA5`，
-- 在 `prescale = 1` 下运行至第 92 拍，`u_rx` 输出线网精确收到 `0xA5` 且 `tvalid = 1, frame_error = 0, overrun_error = 0`！
#guard
  let dut := uart_loopback.inst
    { rst           := Signal.ofList 0 [1, 0, 0]
      s_axis_tdata  := Signal.const 0xA5
      s_axis_tvalid := Signal.ofList 0 [0, 1, 1]
      m_axis_tready := Signal.const 0
      prescale      := Signal.const 1 }
  (dut.m_axis_tvalid 92, dut.m_axis_tdata 92, dut.frame_error 92, dut.overrun_error 92) ==
  ((1 : VVal .unsigned 1), (0xA5 : VVal .unsigned 8), (0 : VVal .unsigned 1), (0 : VVal .unsigned 1))

end ModuleCases.UartLoopback
