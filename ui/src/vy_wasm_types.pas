{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  vy_wasm_types: сталі та типи рушія WebAssembly для ядра Вишні (ADR 0016, ADR 0032,
  етап K4).

  Чиста логіка: без SysUtils, без файлів, без мережі, без винятків, щоб той самий код
  збирався і на хості (тести), і під x86_64-embedded в ядрі. Тут лише спільні сталі
  й типи, на які спираються vy_wasm_load, vy_wasm_exec і публічний vy_wasm.

  Межі безпеки: ліміт сторінок пам'яті (WasmPagesCap), стек значень і міток
  фіксованого розміру (WasmStackMax, WasmLabelMax), глибина викликів (WasmDepthMax).
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
{$Q-}{$R-}
unit vy_wasm_types;

interface

const
  WasmPage = 65536;
  WasmStackMax = 4096;
  WasmLabelMax = 1024;
  WasmDepthMax = 200;
  { FPC RTL для wasip1 має сигнатури до 10 параметрів (типи 42 і 43 у
    зібраному wsm_partition.wasm), тому стеля 8 валила завантаження ще до
    виконання: «параметрів забагато». 16 лишає запас і не міняє решти меж. }
  WasmMaxParams = 16;
  WasmLocalsMax = 1024;
  WasmPagesCap = 256;            { стеля пам'яті програми: 16 МіБ }

type
  TWasmTrap = (wtNone, wtUnreachable, wtStack, wtDivZero, wtOverflow, wtMemory, wtFuel,
    wtDepth, wtHost, wtIndex, wtSig, wtFloat);

  TWasmFuncType = record
    NP: LongInt;
    P: array[0..WasmMaxParams - 1] of Byte;
    NR: LongInt;
    RT: Byte;                    { тип результату: $7F i32, $7E i64 }
    Float: Boolean;              { сигнатура містить f32/f64: тіло не виконується }
  end;

  TWasmImport = record
    ModName, Name: string;
    TypeIdx: LongInt;
  end;

  TWasmExport = record
    Name: string;
    Kind: Byte;                  { 0 функція, 2 пам'ять, 3 глобал }
    Idx: LongInt;
  end;

  TWasmBody = record
    Start, Stop, NLocals: LongInt;   { Start: перша інструкція; Stop: за останнім байтом }
    Float: Boolean;                  { є float-тип або float-локаль: тіло не перевіряємо }
  end;

  TWasmGlobal = record
    Mut: Boolean;
    Ty: Byte;
    Init: QWord;
  end;

  TWasmSeg = record
    Off, Pos, Len: LongInt;      { зсув у пам'яті, позиція даних у модулі, довжина }
  end;

  TWasmModule = record
    Data: AnsiString;
    Types: array of TWasmFuncType;
    Imports: array of TWasmImport;
    Funcs: array of LongInt;
    Bodies: array of TWasmBody;
    Globals: array of TWasmGlobal;
    Segs: array of TWasmSeg;
    HasTable: Boolean;
    Table: array of LongInt;     { номери функцій, -1 = порожньо }
    HasMem: Boolean;
    MemMin, MemMax: LongInt;     { MemMax = -1, якщо не задано }
    Exps: array of TWasmExport;
    StartFunc: LongInt;          { -1, якщо нема }
    JEnd, JElse: array of LongInt;
  end;

  { Повертає номер хост-функції (>= 0) або -1: модулю цей імпорт не видано. }
  TWasmResolve = function(Ctx: Pointer; const ModName, Name: string): LongInt;
  { Виклик хост-функції. Inst вказує на TWasmInst; хост бачить пам'ять через WasmMem*. }
  TWasmHostCall = function(Ctx: Pointer; Inst: Pointer; HostId: LongInt; Args: PQWord;
    NArgs: LongInt; var Res: QWord): TWasmTrap;

  TWasmLabel = record
    Kind: Byte;                  { 0 block, 1 loop, 2 тіло функції }
    Cont, Height, Arity: LongInt;
  end;

  TWasmInst = record
    M: TWasmModule;
    Mem: array of Byte;
    Pages, MaxPages: LongInt;
    Globals: array of QWord;
    HostOf: array of LongInt;
    Stack: array[0..WasmStackMax - 1] of QWord;
    SP: LongInt;
    Labels: array[0..WasmLabelMax - 1] of TWasmLabel;
    LP: LongInt;
    Fuel: Int64;
    Depth: LongInt;
    Ctx: Pointer;
    HostCall: TWasmHostCall;
  end;
  PWasmInst = ^TWasmInst;

implementation

end.
