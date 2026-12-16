# K5: перевірений read-only образ записів

Цей FPC-зріз додає два механізми до K5 block path.

1. VirtIO block capacity читається як явний контракт платформи. Провайдер має повернути стабільне значення capacity у 512-байтових секторах; читання двох 32-бітних половин без перевірки config_generation не є прийнятним snapshot.
2. wsm_fs_readonly сканує обмежений діапазон WSMB-блоків, пропускає лише явно незаписані блоки, передає кожний непорожній payload зовнішньому валідатору та повертає образ тільки після успішної перевірки всіх блоків.

## Межі

- capacity — довжина virtio-blk у 512-байтових секторах. Джерело: [VirtIO 1.2, розділ 5.2.4](https://docs.oasis-open.org/virtio/virtio/v1.2/virtio-v1.2.html).
- Читання 64-бітних полів і декількох полів device configuration має бути узгоджене через config_generation: generation до → обидві 32-бітні частини → generation після; зміна означає повтор читання. Джерело: [VirtIO 1.2, розділ 2.5.1](https://docs.oasis-open.org/virtio/virtio/v1.2/virtio-v1.2.html).
- Поточний TVirtioBlkPlatform.ReadCapacity — обов'язковий контракт; конкретний PCI device-config/MMIO провайдер у цьому зрізі ще не під'єднаний. Fake provider доводить лише політику ядрового коду.
- Read-only image adapter не задає directory/path layout, не монтує /bazar, не інтерпретує та не виконує WSM/Lisp values. Семантичний валідатор передає власник формату.
- Результат до передачі користувачеві повністю валідований або повністю порожній. Паралельна публікація між CPU потребуватиме окремого lock/pointer-swap контракту.
- Це не є QEMU same-disk restart evidence, не доводить write atomicity та не є power-loss durability proof.

Архітектурне походження адаптера: juv4uk/wsm-os-lisp @
f5b78005d448d91bb3f1e3688e49cd47bc49ea88, docs/FS-READONLY-ADAPTER.md
і docs/BLOCK-MECHANISM.md. Реалізація — новий freestanding FPC code без
SysUtils, Classes, Python або динамічної пам'яті.
