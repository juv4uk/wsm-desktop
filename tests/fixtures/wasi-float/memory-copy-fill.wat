;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
(module
  (memory 1)
  (func (export "_start")
    i32.const 0
    i32.const 0
    i32.const 4
    memory.copy
    i32.const 0
    i32.const 255
    i32.const 4
    memory.fill
  )
)
