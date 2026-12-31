{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  vy_wasm: рушій WebAssembly для ядра Вишні (ADR 0016, ADR 0032, етап K4).

  Чиста логіка: без SysUtils, без файлів, без мережі, без винятків, щоб той самий код
  збирався і на хості (тести), і під x86_64-embedded в ядрі. Усі помилки це значення:
  Load і Instantiate повертають текст причини ('' = добре), виконання повертає TWasmTrap.

  Що вміє (свідомо вузько, розширюється, не ламаючись):
    * типи i32 та i64; f32/f64 у таблиці типів чи в локалях не валять
      завантаження (їх тягне FPC RTL), але тіло з float не перевіряється
      і не виконується: виклик дає wtFloat;
    * call_indirect через таблицю 0 з перевіркою підпису (wtSig при невідповідності);
    * керування: block, loop, if/else, br, br_if, br_table, return, call, unreachable;
    * змінні: local.get/set/tee, global.get/set;
    * пам'ять: i32.load/store, load8_s/u, store8, memory.size/grow, сегменти даних;
    * арифметика, порівняння, зсуви i32;
    * імпорти функцій через Resolve: що хост не видав, модуль не отримає
      (так права з картки пакета стають можливостями, див. ADR 0016).

  Межі безпеки: "паливо" на кожну інструкцію, ліміт сторінок пам'яті, глибина викликів,
  стек значень і міток фіксованого розміру, кожен доступ до пам'яті перевіряється.

  Чого v0 НЕ робить: повної валідації типів стеку за специфікацією. Структуру (збалансовані
  блоки, індекси міток, локалів, функцій, глобалів, відомі коди операцій) перевіряє Load;
  порушення типів стеку під час виконання ловить Exec (нестача чи переповнення стека це
  trap), але програма з хибною типізацією може дати нісенітний результат, не небезпеку для
  ядра: пам'ять ядра чужому коду недоступна.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
{$Q-}{$R-}
unit vy_wasm;

interface

uses
  vy_wasm_types, vy_wasm_arith, vy_wasm_exec;

{ Створює екземпляр: резолвить імпорти, виділяє пам'ять, виконує start. '' = добре. }
function WasmInstantiate(const M: TWasmModule; var I: TWasmInst; Resolve: TWasmResolve;
  HostCall: TWasmHostCall; Ctx: Pointer; Fuel: Int64; MaxPages: LongInt): string;
{ Номер експортованої функції за іменем або -1. }
function WasmFindExport(const M: TWasmModule; const Name: string): LongInt;
function WasmTrapText(T: TWasmTrap): string;

{ Доступ хоста до пам'яті модуля (з перевіркою меж). }
function WasmMemRead(const I: TWasmInst; Addr, Len: LongInt; var Dest: AnsiString): Boolean;
function WasmMemWrite(var I: TWasmInst; Addr: LongInt; const Src: RawByteString): Boolean;

implementation

{$POINTERMATH ON}

function WasmTrapText(T: TWasmTrap): string;
begin
  case T of
    wtNone: WasmTrapText := 'без помилок';
    wtUnreachable: WasmTrapText := 'досягнуто unreachable';
    wtStack: WasmTrapText := 'стек: нестача або переповнення';
    wtDivZero: WasmTrapText := 'ділення на нуль';
    wtOverflow: WasmTrapText := 'переповнення цілого';
    wtMemory: WasmTrapText := 'звернення поза пам''яттю';
    wtFuel: WasmTrapText := 'паливо вичерпано';
    wtDepth: WasmTrapText := 'надто глибокі виклики';
    wtHost: WasmTrapText := 'відмова хоста';
    wtIndex: WasmTrapText := 'хибний індекс';
    wtSig: WasmTrapText := 'підпис виклику не збігається';
    wtFloat: WasmTrapText := 'викликано функцію з float-типом (f32/f64)';
  end;
end;

function WasmFindExport(const M: TWasmModule; const Name: string): LongInt;
var
  K: LongInt;
begin
  WasmFindExport := -1;
  for K := 0 to High(M.Exps) do
    if (M.Exps[K].Kind = 0) and (M.Exps[K].Name = Name) then
    begin
      WasmFindExport := M.Exps[K].Idx;
      Exit;
    end;
end;

{ ---------------------------------------------------------------- пам'ять хоста }

function WasmMemRead(const I: TWasmInst; Addr, Len: LongInt; var Dest: AnsiString): Boolean;
var
  K: LongInt;
begin
  Dest := '';
  if (Addr < 0) or (Len < 0) or (Int64(Addr) + Len > Length(I.Mem)) then
  begin
    WasmMemRead := False;
    Exit;
  end;
  SetLength(Dest, Len);
  for K := 0 to Len - 1 do
    Dest[K + 1] := Char(I.Mem[Addr + K + 1]);
  WasmMemRead := True;
end;

function WasmMemWrite(var I: TWasmInst; Addr: LongInt; const Src: RawByteString): Boolean;
var
  K: LongInt;
begin
  if (Addr < 0) or (Int64(Addr) + Length(Src) > Length(I.Mem)) then
  begin
    WasmMemWrite := False;
    Exit;
  end;
  for K := 1 to Length(Src) do
    I.Mem[Addr + K] := Byte(Src[K]);
  WasmMemWrite := True;
end;

function WasmInstantiate(const M: TWasmModule; var I: TWasmInst; Resolve: TWasmResolve;
  HostCall: TWasmHostCall; Ctx: Pointer; Fuel: Int64; MaxPages: LongInt): string;
var
  K, Cap: LongInt;
  Dummy: QWord;
  HasR: Boolean;
  T: TWasmTrap;
  Seg: TWasmSeg;
  J: LongInt;
begin
  I.M := M;
  I.Ctx := Ctx;
  I.HostCall := HostCall;
  I.Fuel := Fuel;
  I.SP := 0;
  I.LP := 0;
  I.Depth := 0;
  SetLength(I.HostOf, Length(M.Imports));
  for K := 0 to High(M.Imports) do
  begin
    I.HostOf[K] := -1;
    if Assigned(Resolve) then
      I.HostOf[K] := Resolve(Ctx, M.Imports[K].ModName, M.Imports[K].Name);
    if I.HostOf[K] < 0 then
    begin
      WasmInstantiate := 'модулю не видано імпорт ' + M.Imports[K].ModName + '.' + M.Imports[K].Name;
      Exit;
    end;
  end;
  SetLength(I.Globals, Length(M.Globals));
  for K := 0 to High(M.Globals) do
    I.Globals[K] := M.Globals[K].Init;
  Cap := MaxPages;
  if (Cap <= 0) or (Cap > WasmPagesCap) then
    Cap := WasmPagesCap;
  SetLength(I.Mem, 0);
  I.Pages := 0;
  I.MaxPages := Cap;
  if M.HasMem then
  begin
    if M.MemMin > Cap then
    begin
      WasmInstantiate := 'пам''яті потрібно ' + IntStr(M.MemMin) + ' сторінок, дозволено ' + IntStr(Cap);
      Exit;
    end;
    if (M.MemMax >= 0) and (M.MemMax < Cap) then
      I.MaxPages := M.MemMax;
    SetLength(I.Mem, M.MemMin * WasmPage);
    I.Pages := M.MemMin;
    for K := 0 to High(M.Segs) do
    begin
      Seg := M.Segs[K];
      if Int64(Seg.Off) + Seg.Len > Length(I.Mem) then
      begin
        WasmInstantiate := 'сегмент даних виходить за пам''ять';
        Exit;
      end;
      for J := 0 to Seg.Len - 1 do
        I.Mem[Seg.Off + J + 1] := Byte(M.Data[Seg.Pos + J]);
    end;
  end;
  if M.StartFunc >= 0 then
  begin
    T := WasmInvoke(I, M.StartFunc, [], Dummy, HasR);
    if T <> wtNone then
    begin
      WasmInstantiate := 'start: ' + WasmTrapText(T);
      Exit;
    end;
  end;
  WasmInstantiate := '';
end;

end.
