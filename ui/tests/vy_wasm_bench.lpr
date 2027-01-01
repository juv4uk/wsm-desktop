{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Вимірювальний інструмент для власного рушія WebAssembly (vy_wasm, #2993).

  Мета - спершу виміряти, а не оптимізувати навмання. Інструмент окремий:
  у систему він не входить, системних API, палива, меж пам'яті й capability
  політики не змінює.

  Що міряє, окремо:
    * load        - розбір і перевірка структури модуля (WasmLoad);
    * instantiate - створення екземпляра (WasmInstantiate);
    * execute     - виконання: арифметичний цикл, лінійна пам'ять, виклики;
    * wasi        - виклик хоста fd_write через імпорт
                    wasi_snapshot_preview1.fd_write: один iovec на 6 байтів,
                    два iovec, одне тіло на 4096 байтів.

  Для кожного випадку друкується: кількість повторів, вхід, контрольна сума,
  витрачене паливо (fuel) і час у мілісекундах. Контрольна сума звіряється з
  нативною FPC-функцією - неправильний результат це помилка, а не швидкий PASS.

  Час - орієнтир, а не тотожність машинних інструкцій: нативна FPC-функція
  рахує те саме алгоритмом тією самою мовою, але іншим компілятором.

  Модулі зібрано в байтах (як у vy_wasm_selftest): інструмент не залежить ні
  від wat2wasm, ні від мережі, ні від сторони, що зібрала модуль.

  Запуск:
    vy_wasm_bench              один прогін, рядки вимірів і DIGEST
    vy_wasm_bench --check      два прогони поспіль; DIGEST мусить збігтися
                               (перевірка відтворюваності, без порога часу)
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program vy_wasm_bench;

uses
  SysUtils, vy_wasm_types, vy_wasm_load, vy_wasm_exec, vy_wasm, vy_wasi;

const
  { (module (func (export "sum") (param i32) (result i32) (local i32 i32)
      ;; acc = 0; for i := 0 to n-1 do acc += i; return acc
    )) }
  ModArith =
    '0061736D0100000001060160017F017F030201000707010373756D00000A2D012B01027F410021014100210202400340' +
    '200120004E0D01200220016A2102200141016A21010C000B0B20020B';

  { (module (memory 1)
      (func (export "mem") (param i32) (result i32) (local i32 i32 i32)
      ;; for i := 0 to n-1: mem[i*4] := i*3+1; acc += mem[i*4]
    )) }
  ModMemory =
    '0061736D0100000001060160017F017F030201000503010001070701036D656D00000A47014501037F41002101410021' +
    '0202400340200120004E0D01200141046C200141036C41016A360200200141046C2802002103200220036A2102200141' +
    '016A21010C000B0B20020B';

  { (module (func (export "inc") (param i32) (result i32) (local.get 0) (i32.const 1) (i32.add))
      (func (export "calls") (param i32) (result i32) (local i32 i32)
      ;; for i := 0 to n-1: acc := inc(acc)
    )) }
  ModCalls =
    '0061736D0100000001060160017F017F0303020000070F0203696E6300000563616C6C7300010A34020700200041016A' +
    '0B2A01027F410021014100210202400340200120004E0D01200210002102200141016A21010C000B0B20020B';

  { (module (import "wasi_snapshot_preview1" "fd_write" (func (param i32 i32 i32 i32) (result i32)))
      (memory 1)
      (data (i32.const 0) "bench\n")
      (data (i32.const 16) (i32.const 0) (i32.const 6))   ;; iovec: ptr=0, len=6
      (func (export "wr") (param i32) (result i32) (local i32 i32 i32)
      ;; for i := 0 to n-1: acc += fd_write(1, 16, 1, 32)
    )) }
  ModWasi =
    '0061736D01000000010E0260047F7F7F7F017F60017F017F02230116776173695F736E617073686F745F707265766965' +
    '77310866645F7772697465000003020101050301000107060102777200010A39013701037F4100210141002102024003' +
    '40200120004E0D01410141104101412010002103200220036A2102200141016A21010C000B0B20020B0B19020041000B' +
    '0662656E63680A0041100B080000000006000000';

  { Та сама fd_write, але iovec-ів два: iov[0] -> "bench\n"@0, iov[1] -> "bench\n"@8. }
  ModWasi2 =
    '0061736D01000000010E0260047F7F7F7F017F60017F017F02230116776173695F736E617073686F745F707265766965' +
    '77310866645F7772697465000003020101050301000107060102777200010A39013701037F4100210141002102024003' +
    '40200120004E0D01410141104102412010002103200220036A2102200141016A21010C000B0B20020B0B2C030041000B' +
    '0662656E63680A0041080B0662656E63680A0041100B1000000000060000000800000006000000';

  { Та сама fd_write, але одне тіло на 4096 байтів: iov -> @0 len=4096. }
  ModWasiBig =
    '0061736D01000000010E0260047F7F7F7F017F60017F017F02230116776173695F736E617073686F745F707265766965' +
    '77310866645F7772697465000003020101050301000107060102777200010A39013701037F4100210141002102024003' +
    '40200120004E0D01410141104101412010002103200220036A2102200141016A21010C000B0B20020B0B19020041000B' +
    '0662656E63680A0041100B080000000000100000';

  { Скільки разів повторювати кожен випадок. Числа підібрані так, щоб час був
    вимірним у мілісекундах, а повний прогін лишався секундами. }
  ArithN = 50000; ArithR = 20;
  MemN = 5000;    MemR = 20;
  CallsN = 50000; CallsR = 20;
  WasiN = 5000;   WasiR = 20;
  { Два iovec в одному виклику і велике тіло: та сама fd_write, інша форма. }
  Wasi2N = 2000;  Wasi2R = 20;
  WasiBigN = 60;  WasiBigR = 4;
  LoadR = 2000;   InstR = 2000;

  { Паливо на один виклик: із запасом, щоб вичерпання не обрізало вимір. }
  FuelBudget = 200000000;

var
  Checks, Failures: LongInt;
  Digest: LongWord;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function Hx(const S: string): AnsiString;
var
  K, V, N: LongInt;
  C: Char;
begin
  Hx := '';
  V := 0;
  N := 0;
  for K := 1 to Length(S) do
  begin
    C := S[K];
    case C of
      '0'..'9': V := V * 16 + Ord(C) - 48;
      'A'..'F': V := V * 16 + Ord(C) - 55;
      'a'..'f': V := V * 16 + Ord(C) - 87;
    else
      Continue;
    end;
    Inc(N);
    if N = 2 then
    begin
      Hx := Hx + Char(V);
      V := 0;
      N := 0;
    end;
  end;
end;

{ FNV-1a 32: стабільний відбиток детермінованої частини виміру (без часу). }
procedure DigestAdd(const S: string);
var
  K: LongInt;
begin
  for K := 1 to Length(S) do
  begin
    Digest := Digest xor LongWord(Ord(S[K]));
    Digest := Digest * 16777619;
  end;
end;

{ Мілісекунди. Молодшої одиниці в цьому RTL немає (fpgettimeofday у ньому
  не оголошено), тож число повторів підібране так, щоб кожен випадок тривав
  десятки мілісекунд, а не один тик. }
function NowMs: QWord;
begin
  NowMs := GetTickCount64;
end;

{ --- нативні відповідники: те саме алгоритмом тією самою мовою --- }

function NativeSum(N: LongInt): LongWord;
var
  I: LongInt;
  Acc: LongWord;
begin
  Acc := 0;
  for I := 0 to N - 1 do
    Acc := Acc + LongWord(I);
  NativeSum := Acc;
end;

var
  NativeMem: array[0..MemN - 1] of LongWord;

function NativeMemSum(N: LongInt): LongWord;
var
  I: LongInt;
  Acc: LongWord;
begin
  Acc := 0;
  for I := 0 to N - 1 do
  begin
    NativeMem[I] := LongWord(I) * 3 + 1;
    Acc := Acc + NativeMem[I];
  end;
  NativeMemSum := Acc;
end;

function NativeInc(X: LongWord): LongWord; inline;
begin
  NativeInc := X + 1;
end;

function NativeCalls(N: LongInt): LongWord;
var
  I: LongInt;
  Acc: LongWord;
begin
  Acc := 0;
  for I := 0 to N - 1 do
    Acc := NativeInc(Acc);
  NativeCalls := Acc;
end;

{ --- один вимір --- }

type
  TCase = record
    Name: string;
    Repeats: LongInt;
    Input: LongInt;
    Checksum: LongWord;
    Fuel: QWord;
    Ms: QWord;
  end;

var
  Cases: array of TCase;
  CaseCount: LongInt;

procedure AddCase(const Name: string; Repeats, Input: LongInt;
  Checksum: LongWord; Fuel: QWord; Ms: QWord);
begin
  if CaseCount >= Length(Cases) then
    SetLength(Cases, CaseCount + 8);
  Cases[CaseCount].Name := Name;
  Cases[CaseCount].Repeats := Repeats;
  Cases[CaseCount].Input := Input;
  Cases[CaseCount].Checksum := Checksum;
  Cases[CaseCount].Fuel := Fuel;
  Cases[CaseCount].Ms := Ms;
  Inc(CaseCount);
end;

{ Завантажує модуль і створює екземпляр; '' = добре. }
function Boot(const Hex: string; var M: TWasmModule; var Inst: TWasmInst;
  var H: TWasiHost): string;
var
  Bytes: AnsiString;
begin
  Bytes := Hx(Hex);
  Boot := WasmLoad(Bytes, M);
  if Boot <> '' then Exit;
  H := Default(TWasiHost);
  Inst := Default(TWasmInst);
  Boot := WasmInstantiate(M, Inst, @WasiResolve, @WasiCall, @H, FuelBudget, 0);
end;

procedure BenchArith;
var
  M: TWasmModule;
  Inst: TWasmInst;
  H: TWasiHost;
  Err: string;
  I: LongInt;
  Fn: LongInt;
  Res: QWord;
  Has: Boolean;
  Trap: TWasmTrap;
  Sum, Expected: LongWord;
  Fuel: QWord;
  T0: QWord;
begin
  Err := Boot(ModArith, M, Inst, H);
  if Err <> '' then begin Check('arith: завантаження', False); Exit; end;
  Fn := WasmFindExport(M, 'sum');
  Sum := 0;
  Fuel := 0;
  T0 := NowMs;
  for I := 1 to ArithR do
  begin
    Inst.Fuel := FuelBudget;
    Trap := WasmInvoke(Inst, Fn, [QWord(ArithN)], Res, Has);
    if (Trap <> wtNone) or not Has then begin Check('arith: виконання', False); Exit; end;
    Sum := Sum + LongWord(Res);
    Fuel := Fuel + QWord(FuelBudget - Inst.Fuel);
  end;
  AddCase('arith', ArithR, ArithN, Sum, Fuel, NowMs - T0);
  Expected := LongWord(ArithR) * NativeSum(ArithN);
  Check('arith: контрольна сума = нативна FPC', Sum = Expected);
  Check('arith: паливо спожито', Fuel > 0);
end;

procedure BenchMemory;
var
  M: TWasmModule;
  Inst: TWasmInst;
  H: TWasiHost;
  Err: string;
  I: LongInt;
  Fn: LongInt;
  Res: QWord;
  Has: Boolean;
  Trap: TWasmTrap;
  Sum, Expected: LongWord;
  Fuel: QWord;
  T0: QWord;
begin
  Err := Boot(ModMemory, M, Inst, H);
  if Err <> '' then begin Check('memory: завантаження', False); Exit; end;
  Fn := WasmFindExport(M, 'mem');
  Sum := 0;
  Fuel := 0;
  T0 := NowMs;
  for I := 1 to MemR do
  begin
    Inst.Fuel := FuelBudget;
    Trap := WasmInvoke(Inst, Fn, [QWord(MemN)], Res, Has);
    if (Trap <> wtNone) or not Has then begin Check('memory: виконання', False); Exit; end;
    Sum := Sum + LongWord(Res);
    Fuel := Fuel + QWord(FuelBudget - Inst.Fuel);
  end;
  AddCase('memory', MemR, MemN, Sum, Fuel, NowMs - T0);
  Expected := LongWord(MemR) * NativeMemSum(MemN);
  Check('memory: контрольна сума = нативна FPC', Sum = Expected);
end;

procedure BenchCalls;
var
  M: TWasmModule;
  Inst: TWasmInst;
  H: TWasiHost;
  Err: string;
  I: LongInt;
  Fn: LongInt;
  Res: QWord;
  Has: Boolean;
  Trap: TWasmTrap;
  Sum, Expected: LongWord;
  Fuel: QWord;
  T0: QWord;
begin
  Err := Boot(ModCalls, M, Inst, H);
  if Err <> '' then begin Check('calls: завантаження', False); Exit; end;
  Fn := WasmFindExport(M, 'calls');
  Sum := 0;
  Fuel := 0;
  T0 := NowMs;
  for I := 1 to CallsR do
  begin
    Inst.Fuel := FuelBudget;
    Trap := WasmInvoke(Inst, Fn, [QWord(CallsN)], Res, Has);
    if (Trap <> wtNone) or not Has then begin Check('calls: виконання', False); Exit; end;
    Sum := Sum + LongWord(Res);
    Fuel := Fuel + QWord(FuelBudget - Inst.Fuel);
  end;
  AddCase('calls', CallsR, CallsN, Sum, Fuel, NowMs - T0);
  Expected := LongWord(CallsR) * NativeCalls(CallsN);
  Check('calls: контрольна сума = нативна FPC', Sum = Expected);
end;

procedure BenchWasiCase(const CaseName, Hex: string; N, R, PerCall: LongInt);
var
  M: TWasmModule;
  Inst: TWasmInst;
  H: TWasiHost;
  Err: string;
  I: LongInt;
  Fn: LongInt;
  Res: QWord;
  Has: Boolean;
  Trap: TWasmTrap;
  Sum: LongWord;
  Fuel: QWord;
  T0: QWord;
begin
  Err := Boot(Hex, M, Inst, H);
  if Err <> '' then
  begin
    WriteLn(CaseName, ': ', Err);
    Check(CaseName + ': завантаження', False);
    Exit;
  end;
  Fn := WasmFindExport(M, 'wr');
  Sum := 0;
  Fuel := 0;
  T0 := NowMs;
  for I := 1 to R do
  begin
    Inst.Fuel := FuelBudget;
    Trap := WasmInvoke(Inst, Fn, [QWord(N)], Res, Has);
    if (Trap <> wtNone) or not Has then
    begin
      Check(CaseName + ': виконання', False);
      Exit;
    end;
    Sum := Sum + LongWord(Res);
    Fuel := Fuel + QWord(FuelBudget - Inst.Fuel);
  end;
  AddCase(CaseName, R, N, Sum, Fuel, NowMs - T0);
  Check(CaseName + ': кожен виклик повернув 0', Sum = 0);
  Check(CaseName + ': вивід зібрано в буфер хоста', Length(H.Out) = R * N * PerCall);
end;

procedure BenchWasi;
begin
  { Один iovec на 6 байтів, два iovec по 6, одне тіло на 4096. }
  BenchWasiCase('wasi_fd_write', ModWasi, WasiN, WasiR, 6);
  BenchWasiCase('wasi_fd_write_2iov', ModWasi2, Wasi2N, Wasi2R, 12);
  BenchWasiCase('wasi_fd_write_4096', ModWasiBig, WasiBigN, WasiBigR, 4096);
end;

procedure BenchLoadInstantiate;
var
  M: TWasmModule;
  Inst: TWasmInst;
  H: TWasiHost;
  Bytes: AnsiString;
  Err: string;
  I: LongInt;
  T0: QWord;
  MsLoad, MsInst: QWord;
begin
  Bytes := Hx(ModArith);
  T0 := NowMs;
  for I := 1 to LoadR do
  begin
    Err := WasmLoad(Bytes, M);
    if Err <> '' then begin Check('load: розбір', False); Exit; end;
  end;
  MsLoad := NowMs - T0;
  H := Default(TWasiHost);
  T0 := NowMs;
  for I := 1 to InstR do
  begin
    Inst := Default(TWasmInst);
    Err := WasmInstantiate(M, Inst, @WasiResolve, @WasiCall, @H, FuelBudget, 0);
    if Err <> '' then begin Check('instantiate: створення', False); Exit; end;
  end;
  MsInst := NowMs - T0;
  WriteLn('load        repeats=', LoadR, ' bytes=', Length(Bytes), ' ms=', MsLoad);
  WriteLn('instantiate repeats=', InstR, ' ms=', MsInst);
  Check('load: 2000 розборів без помилки', True);
end;

procedure RunAll;
begin
  CaseCount := 0;
  SetLength(Cases, 0);
  BenchLoadInstantiate;
  BenchArith;
  BenchMemory;
  BenchCalls;
  BenchWasi;
end;

function DigestText: string;
var
  I: LongInt;
begin
  DigestText := '';
  for I := 0 to CaseCount - 1 do
    DigestText := DigestText + Cases[I].Name + ' ' + IntToStr(Cases[I].Checksum) + ' ' +
      IntToStr(Cases[I].Fuel) + ';';
end;

var
  I: LongInt;
  T0: QWord;
  Ms: QWord;
  FirstDigest: LongWord;
  CheckMode: Boolean;
begin
  CheckMode := (ParamCount >= 1) and (ParamStr(1) = '--check');
  Checks := 0;
  Failures := 0;
  Digest := 2166136261;

  RunAll;
  for I := 0 to CaseCount - 1 do
  begin
    WriteLn(Cases[I].Name, ' repeats=', Cases[I].Repeats, ' n=', Cases[I].Input,
      ' checksum=', Cases[I].Checksum, ' fuel=', Cases[I].Fuel, ' ms=', Cases[I].Ms);
    DigestAdd(Cases[I].Name + ' ' + IntToStr(Cases[I].Checksum) + ' ' +
      IntToStr(Cases[I].Fuel));
  end;
  WriteLn('DIGEST=', IntToHex(Digest, 8));

  { Нативні відповідники: той самий алгоритм, інший компілятор. Повторів у
    сто разів більше, бо один нативний прогін коротший за тик годинника
    (1 мс), і чесніше показати вимірний час, ніж нуль. }
  T0 := NowMs;
  I := 0;
  while I < ArithR * 100 do begin NativeSum(ArithN); Inc(I); end;
  WriteLn('native arith   repeats=', ArithR * 100, ' n=', ArithN, ' ms=', NowMs - T0);
  T0 := NowMs;
  I := 0;
  while I < MemR * 100 do begin NativeMemSum(MemN); Inc(I); end;
  WriteLn('native memory  repeats=', MemR * 100, ' n=', MemN, ' ms=', NowMs - T0);
  T0 := NowMs;
  I := 0;
  while I < CallsR * 100 do begin NativeCalls(CallsN); Inc(I); end;
  WriteLn('native calls   repeats=', CallsR * 100, ' n=', CallsN, ' ms=', NowMs - T0);

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures > 0 then Halt(1);

  if CheckMode then
  begin
    FirstDigest := Digest;
    Digest := 2166136261;
    RunAll;
    for I := 0 to CaseCount - 1 do
      DigestAdd(Cases[I].Name + ' ' + IntToStr(Cases[I].Checksum) + ' ' +
        IntToStr(Cases[I].Fuel));
    if Digest <> FirstDigest then
    begin
      WriteLn('WASM_BENCH_FAIL: два прогони дали різний відбиток');
      Halt(1);
    end;
    WriteLn('WASM_BENCH_DETERMINISTIC_OK digest=', IntToHex(Digest, 8));
  end;
end.
