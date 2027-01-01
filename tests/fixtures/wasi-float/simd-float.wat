;; SPDX-License-Identifier: LicenseRef-VOLNOSTI
(module
  (func (export "_start")
    v128.const i32x4 0 0 0 0
    v128.const i32x4 0 0 0 0
    f32x4.add
    drop
  )
)
