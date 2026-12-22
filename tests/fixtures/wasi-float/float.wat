;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
(module
  (type (func (param f64)))
  (memory 1)
  (func (export "_start") (type 0) (param f64) (local f32)
    local.get 0
    drop
    i32.const 0
    f64.load
    drop
    f32.const 0
    i32.trunc_sat_f32_s
    drop
  )
)
