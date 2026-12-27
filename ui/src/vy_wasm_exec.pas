{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  vy_wasm_exec: виконання інструкцій WebAssembly для ядра Вишні (ADR 0016, ADR 0032,
  етап K4).

  Чиста логіка: без SysUtils, без файлів, без мережі, без винятків, щоб той самий код
  збирався і на хості (тести), і під x86_64-embedded в ядрі. Виконання повертає
  TWasmTrap; помилок-винятків нема.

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
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
{$Q-}{$R-}
unit vy_wasm_exec;

interface

uses
  vy_wasm_types;

function IntStr(V: LongInt): string;
function SExt(V: QWord; Bits: LongInt): QWord;
function Sar64(V: QWord; N: LongInt): QWord;
function Sgn(A: QWord; Wide: Boolean): Int64;
{ K: 0 eq, 1 ne, 2 lt_s, 3 lt_u, 4 gt_s, 5 gt_u, 6 le_s, 7 le_u, 8 ge_s, 9 ge_u }
function CmpOp(K: LongInt; A, B: QWord; Wide: Boolean): QWord;
{ K: 0 add, 1 sub, 2 mul, 3 div_s, 4 div_u, 5 rem_s, 6 rem_u, 7 and, 8 or, 9 xor,
  10 shl, 11 shr_s, 12 shr_u, 13 rotl, 14 rotr }
function BinOp(K: LongInt; A, B: QWord; Wide: Boolean; var R: QWord): TWasmTrap;
{ K: 0 clz, 1 ctz, 2 popcnt }
function UnOp(K: LongInt; A: QWord; Wide: Boolean): QWord;
function FuncTy(const M: TWasmModule; Fn: LongInt): TWasmFuncType;
function SameSig(const A, B: TWasmFuncType): Boolean;
function Exec(var I: TWasmInst; Fn: LongInt): TWasmTrap;
{ Викликає функцію; Res має сенс, якщо HasRes. Паливо задає I.Fuel до виклику. }
function WasmInvoke(var I: TWasmInst; Fn: LongInt; const Args: array of QWord;
  var Res: QWord; var HasRes: Boolean): TWasmTrap;

implementation

{$POINTERMATH ON}

function IntStr(V: LongInt): string;
begin
  Str(V, IntStr);
end;

{ ---------------------------------------------------------------- виконання }

{ Значення на стеку 64-бітні. i32 лежить розширений нулями (старші 32 біти завжди 0). }

function SExt(V: QWord; Bits: LongInt): QWord;
begin
  if Bits >= 64 then
  begin
    SExt := V;
    Exit;
  end;
  if ((V shr (Bits - 1)) and 1) <> 0 then
    SExt := V or (High(QWord) shl Bits)
  else
    SExt := V and ((QWord(1) shl Bits) - 1);
end;

function Sar64(V: QWord; N: LongInt): QWord;
begin
  if N = 0 then
  begin
    Sar64 := V;
    Exit;
  end;
  Sar64 := V shr N;
  if V >= QWord($8000000000000000) then
    Sar64 := Sar64 or (High(QWord) shl (64 - N));
end;

function Sgn(A: QWord; Wide: Boolean): Int64;
begin
  if Wide then
    Sgn := Int64(A)
  else
    Sgn := Int64(LongInt(LongWord(A)));
end;

{ K: 0 eq, 1 ne, 2 lt_s, 3 lt_u, 4 gt_s, 5 gt_u, 6 le_s, 7 le_u, 8 ge_s, 9 ge_u }
function CmpOp(K: LongInt; A, B: QWord; Wide: Boolean): QWord;
var
  SA, SB: Int64;
  R: Boolean;
begin
  if not Wide then
  begin
    A := A and $FFFFFFFF;
    B := B and $FFFFFFFF;
  end;
  SA := Sgn(A, Wide);
  SB := Sgn(B, Wide);
  case K of
    0: R := A = B;
    1: R := A <> B;
    2: R := SA < SB;
    3: R := A < B;
    4: R := SA > SB;
    5: R := A > B;
    6: R := SA <= SB;
    7: R := A <= B;
    8: R := SA >= SB;
  else
    R := A >= B;
  end;
  if R then
    CmpOp := 1
  else
    CmpOp := 0;
end;

{ K: 0 add, 1 sub, 2 mul, 3 div_s, 4 div_u, 5 rem_s, 6 rem_u, 7 and, 8 or, 9 xor,
  10 shl, 11 shr_s, 12 shr_u, 13 rotl, 14 rotr }
function BinOp(K: LongInt; A, B: QWord; Wide: Boolean; var R: QWord): TWasmTrap;
var
  Mask: QWord;
  Bits, N: LongInt;
  SA, SB, MinS: Int64;
begin
  BinOp := wtNone;
  R := 0;
  if Wide then
  begin
    Mask := High(QWord);
    Bits := 64;
    MinS := Low(Int64);
  end
  else
  begin
    Mask := $FFFFFFFF;
    Bits := 32;
    MinS := -2147483648;
  end;
  A := A and Mask;
  B := B and Mask;
  SA := Sgn(A, Wide);
  SB := Sgn(B, Wide);
  N := LongInt(B and QWord(Bits - 1));
  case K of
    0: R := (A + B) and Mask;
    1: R := (A - B) and Mask;
    2: R := (A * B) and Mask;
    3:
      if SB = 0 then
        BinOp := wtDivZero
      else if (SA = MinS) and (SB = -1) then
        BinOp := wtOverflow
      else
        R := QWord(SA div SB) and Mask;
    4:
      if B = 0 then
        BinOp := wtDivZero
      else
        R := A div B;
    5:
      if SB = 0 then
        BinOp := wtDivZero
      else if SB = -1 then
        R := 0
      else
        R := QWord(SA mod SB) and Mask;
    6:
      if B = 0 then
        BinOp := wtDivZero
      else
        R := A mod B;
    7: R := A and B;
    8: R := A or B;
    9: R := A xor B;
    10: R := (A shl N) and Mask;
    11: R := Sar64(QWord(SA), N) and Mask;
    12: R := A shr N;
    13:
      if N = 0 then
        R := A
      else
        R := ((A shl N) or (A shr (Bits - N))) and Mask;
    14:
      if N = 0 then
        R := A
      else
        R := ((A shr N) or (A shl (Bits - N))) and Mask;
  end;
end;

{ K: 0 clz, 1 ctz, 2 popcnt }
function UnOp(K: LongInt; A: QWord; Wide: Boolean): QWord;
var
  Bits, N, C: LongInt;
begin
  if Wide then
    Bits := 64
  else
  begin
    Bits := 32;
    A := A and $FFFFFFFF;
  end;
  C := 0;
  case K of
    0:
      begin
        for N := Bits - 1 downto 0 do
          if ((A shr N) and 1) = 0 then
            Inc(C)
          else
            Break;
      end;
    1:
      begin
        for N := 0 to Bits - 1 do
          if ((A shr N) and 1) = 0 then
            Inc(C)
          else
            Break;
      end;
  else
    for N := 0 to Bits - 1 do
      if ((A shr N) and 1) <> 0 then
        Inc(C);
  end;
  UnOp := QWord(C);
end;

function FuncTy(const M: TWasmModule; Fn: LongInt): TWasmFuncType;
begin
  if Fn < Length(M.Imports) then
    FuncTy := M.Types[M.Imports[Fn].TypeIdx]
  else
    FuncTy := M.Types[M.Funcs[Fn - Length(M.Imports)]];
end;

function SameSig(const A, B: TWasmFuncType): Boolean;
var
  K: LongInt;
begin
  SameSig := (A.NP = B.NP) and (A.NR = B.NR) and ((A.NR = 0) or (A.RT = B.RT));
  if SameSig then
    for K := 0 to A.NP - 1 do
      if A.P[K] <> B.P[K] then
      begin
        SameSig := False;
        Exit;
      end;
end;

function Exec(var I: TWasmInst; Fn: LongInt): TWasmTrap;
var
  T: TWasmTrap;
  Pc, Base, LBase, NImp, OpBase, OpPos: LongInt;
  Body: TWasmBody;
  Ty: TWasmFuncType;
  Op, BT: Byte;
  Done: Boolean;
  A, B, V64, Q: QWord;
  X: LongWord;
  Addr, K, N, Cnt, Tgt, Sz: LongInt;
  HostRes: QWord;
  { Код модуля як масив з 1-базовою адресацією (як AnsiString), без звернень до рядка. }
  Code: PByte;
  { Гарячий цикл тримає лічильник, вершину стека й паливо у локальних змінних, які
    не захоплюють вкладені процедури, тож лишаються в регістрах. Перед повільним
    шляхом їх записують у Pc, I.SP, I.Fuel і зчитують назад. }
  P, S, Tg2: LongInt;
  Fl: Int64;
  Stk: PQWord;
  Hot: Boolean;

  function Pop: QWord;
  begin
    if I.SP <= OpBase then
    begin
      T := wtStack;
      Pop := 0;
      Exit;
    end;
    Dec(I.SP);
    Pop := I.Stack[I.SP];
  end;

  procedure Push(V: QWord);
  begin
    if I.SP >= WasmStackMax then
    begin
      T := wtStack;
      Exit;
    end;
    I.Stack[I.SP] := V;
    Inc(I.SP);
  end;

  function U32: LongWord;
  var
    Sh: LongInt;
    Bt: Byte;
  begin
    Bt := Code[Pc];
    Inc(Pc);
    if Bt < $80 then
    begin
      U32 := Bt;
      Exit;
    end;
    U32 := Bt and $7F;
    Sh := 7;
    repeat
      Bt := Code[Pc];
      Inc(Pc);
      U32 := U32 or (LongWord(Bt and $7F) shl Sh);
      Inc(Sh, 7);
    until ((Bt and $80) = 0) or (Sh > 28);
  end;

  function S32: LongInt;
  var
    Sh: LongInt;
    Bt: Byte;
    Acc: Int64;
  begin
    Acc := 0;
    Sh := 0;
    repeat
      Bt := Code[Pc];
      Inc(Pc);
      Acc := Acc or (Int64(Bt and $7F) shl Sh);
      Inc(Sh, 7);
    until ((Bt and $80) = 0) or (Sh >= 35);
    if (Sh < 64) and ((Bt and $40) <> 0) then
      Acc := Acc or (Int64(-1) shl Sh);
    S32 := LongInt(Acc);
  end;

  function S64: QWord;
  var
    Sh: LongInt;
    Bt: Byte;
    Acc: QWord;
  begin
    Acc := 0;
    Sh := 0;
    repeat
      Bt := Code[Pc];
      Inc(Pc);
      if Sh < 64 then
        Acc := Acc or (QWord(Bt and $7F) shl Sh);
      Inc(Sh, 7);
    until ((Bt and $80) = 0) or (Sh >= 70);
    if (Sh < 64) and ((Bt and $40) <> 0) then
      Acc := Acc or (High(QWord) shl Sh);
    S64 := Acc;
  end;

  procedure Finish;
  var
    R: QWord;
  begin
    R := 0;
    if Ty.NR = 1 then
    begin
      R := Pop;
      if T <> wtNone then
        Exit;
    end;
    I.SP := Base;
    if Ty.NR = 1 then
    begin
      OpBase := 0;
      Push(R);
    end;
    I.LP := LBase;
    Dec(I.Depth);
    Done := True;
  end;

  procedure Branch(Nn: LongInt);
  var
    Tg, Ar, H, Kk: LongInt;
  begin
    Tg := I.LP - 1 - Nn;
    if (Tg < LBase) or (Tg >= I.LP) then
    begin
      T := wtIndex;
      Exit;
    end;
    if Tg = LBase then
    begin
      Finish;
      Exit;
    end;
    Ar := I.Labels[Tg].Arity;
    H := I.Labels[Tg].Height;
    if I.SP - Ar < H then
    begin
      T := wtStack;
      Exit;
    end;
    for Kk := 0 to Ar - 1 do
      I.Stack[H + Kk] := I.Stack[I.SP - Ar + Kk];
    I.SP := H + Ar;
    Pc := I.Labels[Tg].Cont;
    if I.Labels[Tg].Kind = 1 then
      I.LP := Tg + 1
    else
      I.LP := Tg;
  end;

  procedure PushLabel(Kind: Byte; Cont, Arity: LongInt);
  begin
    if I.LP >= WasmLabelMax then
    begin
      T := wtStack;
      Exit;
    end;
    I.Labels[I.LP].Kind := Kind;
    I.Labels[I.LP].Cont := Cont;
    I.Labels[I.LP].Height := I.SP;
    I.Labels[I.LP].Arity := Arity;
    Inc(I.LP);
  end;

  { align+offset; для запису спершу знімає значення, далі адресу; повертає перевірену адресу }
  function MemAddr(Size: LongInt; IsStore: Boolean; var Val: QWord): LongInt;
  var
    Off: LongWord;
    Ad: Int64;
  begin
    U32;
    Off := U32;
    Val := 0;
    if IsStore then
      Val := Pop;
    Ad := Int64(Pop and $FFFFFFFF) + Int64(Off);
    if (T = wtNone) and (Ad + Size > Length(I.Mem)) then
      T := wtMemory;
    if T <> wtNone then
      MemAddr := 0
    else
      MemAddr := LongInt(Ad);
  end;

  { Найкоротший доведений leaf-виклик із виміряного ModCalls: один параметр,
    local.get 0; i32.const (однобайтовий SLEB); i32.add; end.
    Усе інше йде через повний Exec без зміни поведінки. }
  function TryExecLeafI32Add(LeafFn: LongInt): Boolean;
  var
    LeafBody: TWasmBody;
    LeafTy: TWasmFuncType;
    StackBase: LongInt;
    Immediate: Byte;
    Addend, Sum: QWord;
  begin
    TryExecLeafI32Add := False;
    if (LeafFn < NImp) or (LeafFn >= NImp + Length(I.M.Funcs)) then
      Exit;
    LeafBody := I.M.Bodies[LeafFn - NImp];
    LeafTy := I.M.Types[I.M.Funcs[LeafFn - NImp]];
    if (LeafTy.NP <> 1) or (LeafTy.P[0] <> $7F) or
      (LeafTy.NR <> 1) or (LeafTy.RT <> $7F) or LeafTy.Float or
      LeafBody.Float or (LeafBody.NLocals <> 0) or
      (LeafBody.Stop - LeafBody.Start <> 6) then
      Exit;
    if (I.Fuel <= 4) or (I.Depth >= WasmDepthMax) or
      (I.LP >= WasmLabelMax) or (I.SP < LeafTy.NP) then
      Exit;
    StackBase := I.SP - LeafTy.NP;
    if StackBase + LeafTy.NP + LeafBody.NLocals + 2 >= WasmStackMax then
      Exit;
    if (Code[LeafBody.Start] <> $20) or (Code[LeafBody.Start + 1] <> 0) or
      (Code[LeafBody.Start + 2] <> $41) or
      (Code[LeafBody.Start + 4] <> $6A) or
      (Code[LeafBody.Start + 5] <> $0B) then
      Exit;
    Immediate := Code[LeafBody.Start + 3];
    if Immediate >= $80 then
      Exit;
    if (Immediate and $40) <> 0 then
      Addend := QWord(LongInt(Immediate) - $80)
    else
      Addend := Immediate;
    Sum := (I.Stack[StackBase] and $FFFFFFFF) + Addend;
    I.Stack[StackBase] := Sum and $FFFFFFFF;
    I.SP := StackBase + 1;
    I.Fuel := I.Fuel - 4;
    TryExecLeafI32Add := True;
  end;

  function LoadN(Ad, Size: LongInt): QWord;
  var
    Kk: LongInt;
  begin
{$IFDEF ENDIAN_LITTLE}
    case Size of
      1: begin LoadN := I.Mem[Ad + 1]; Exit; end;
      2: begin LoadN := PWord(@I.Mem[Ad + 1])^; Exit; end;
      4: begin LoadN := PLongWord(@I.Mem[Ad + 1])^; Exit; end;
      8: begin LoadN := PQWord(@I.Mem[Ad + 1])^; Exit; end;
    end;
{$ENDIF}
    LoadN := 0;
    for Kk := Size - 1 downto 0 do
      LoadN := (LoadN shl 8) or I.Mem[Ad + Kk + 1];
  end;

  procedure StoreN(Ad, Size: LongInt; V: QWord);
  var
    Kk: LongInt;
  begin
{$IFDEF ENDIAN_LITTLE}
    case Size of
      1: begin I.Mem[Ad + 1] := Byte(V); Exit; end;
      2: begin PWord(@I.Mem[Ad + 1])^ := Word(V); Exit; end;
      4: begin PLongWord(@I.Mem[Ad + 1])^ := LongWord(V); Exit; end;
      8: begin PQWord(@I.Mem[Ad + 1])^ := V; Exit; end;
    end;
{$ENDIF}
    for Kk := 0 to Size - 1 do
    begin
      I.Mem[Ad + Kk + 1] := Byte(V);
      V := V shr 8;
    end;
  end;

  function MemSize(O: Byte): LongInt;
  begin
    case O of
      $29, $37: MemSize := 8;
      $28, $34, $35, $36, $3E: MemSize := 4;
      $2E, $2F, $32, $33, $3B, $3D: MemSize := 2;
    else
      MemSize := 1;
    end;
  end;

begin
  T := wtNone;
  Done := False;
  NImp := Length(I.M.Imports);
  if (Fn < 0) or (Fn >= NImp + Length(I.M.Funcs)) then
  begin
    Exec := wtIndex;
    Exit;
  end;
  if Fn < NImp then
  begin
    Ty := I.M.Types[I.M.Imports[Fn].TypeIdx];
    if Ty.Float then
    begin
      Exec := wtFloat;
      Exit;
    end;
    if I.SP < Ty.NP then
    begin
      Exec := wtStack;
      Exit;
    end;
    if not Assigned(I.HostCall) then
    begin
      Exec := wtHost;
      Exit;
    end;
    HostRes := 0;
    T := I.HostCall(I.Ctx, @I, I.HostOf[Fn], @I.Stack[I.SP - Ty.NP], Ty.NP, HostRes);
    if T <> wtNone then
    begin
      Exec := T;
      Exit;
    end;
    Dec(I.SP, Ty.NP);
    if Ty.NR = 1 then
    begin
      if I.SP >= WasmStackMax then
      begin
        Exec := wtStack;
        Exit;
      end;
      if Ty.RT = $7F then
        HostRes := HostRes and $FFFFFFFF;
      I.Stack[I.SP] := HostRes;
      Inc(I.SP);
    end;
    Exec := wtNone;
    Exit;
  end;
  Body := I.M.Bodies[Fn - NImp];
  Ty := I.M.Types[I.M.Funcs[Fn - NImp]];
  if Ty.Float or Body.Float then
  begin
    Exec := wtFloat;
    Exit;
  end;
  if I.Depth >= WasmDepthMax then
  begin
    Exec := wtDepth;
    Exit;
  end;
  if I.SP < Ty.NP then
  begin
    Exec := wtStack;
    Exit;
  end;
  Base := I.SP - Ty.NP;
  if Base + Ty.NP + Body.NLocals + 2 >= WasmStackMax then
  begin
    Exec := wtStack;
    Exit;
  end;
  for K := Ty.NP to Ty.NP + Body.NLocals - 1 do
    I.Stack[Base + K] := 0;
  I.SP := Base + Ty.NP + Body.NLocals;
  OpBase := I.SP;
  Inc(I.Depth);
  LBase := I.LP;
  PushLabel(2, Body.Stop, Ty.NR);
  if T <> wtNone then
  begin
    Exec := T;
    Exit;
  end;
  Pc := Body.Start;
  Code := PByte(Pointer(I.M.Data)) - 1;
  P := Pc;
  S := I.SP;
  Fl := I.Fuel;
  Stk := @I.Stack[0];
  while (not Done) and (T = wtNone) do
  begin
    Dec(Fl);
    if Fl <= 0 then
    begin
      I.Fuel := Fl;
      I.SP := S;
      Exec := wtFuel;
      Exit;
    end;
    Op := Code[P];
    Inc(P);
    Hot := True;
    case Op of
      $0B:
        if I.LP - 1 = LBase then
          Hot := False
        else
          Dec(I.LP);
      $02, $03:
        begin
          BT := Code[P];
          if I.LP >= WasmLabelMax then
            T := wtStack
          else
          begin
            if Op = $02 then
            begin
              I.Labels[I.LP].Kind := 0;
              I.Labels[I.LP].Cont := I.M.JEnd[P - 1] + 1;
              I.Labels[I.LP].Arity := Ord(BT <> $40);
            end
            else
            begin
              I.Labels[I.LP].Kind := 1;
              I.Labels[I.LP].Cont := P + 1;
              I.Labels[I.LP].Arity := 0;
            end;
            I.Labels[I.LP].Height := S;
            Inc(I.LP);
          end;
          Inc(P);
        end;
      $0C:
        begin
          BT := Code[P];
          Hot := False;
          if BT < $80 then
          begin
            Tg2 := I.LP - 1 - BT;
            if (Tg2 > LBase) and (Tg2 < I.LP) and (I.Labels[Tg2].Arity = 0)
              and (S >= I.Labels[Tg2].Height) then
            begin
              Hot := True;
              S := I.Labels[Tg2].Height;
              P := I.Labels[Tg2].Cont;
              if I.Labels[Tg2].Kind = 1 then
                I.LP := Tg2 + 1
              else
                I.LP := Tg2;
            end;
          end;
        end;
      $0D:
        begin
          BT := Code[P];
          Hot := False;
          if (BT < $80) and (S > OpBase) then
          begin
            if LongWord(Stk[S - 1]) = 0 then
            begin
              Hot := True;
              Dec(S);
              Inc(P);
            end
            else
            begin
              Tg2 := I.LP - 1 - BT;
              if (Tg2 > LBase) and (Tg2 < I.LP) and (I.Labels[Tg2].Arity = 0)
                and (S - 1 >= I.Labels[Tg2].Height) then
              begin
                Hot := True;
                S := I.Labels[Tg2].Height;
                P := I.Labels[Tg2].Cont;
                if I.Labels[Tg2].Kind = 1 then
                  I.LP := Tg2 + 1
                else
                  I.LP := Tg2;
              end;
            end;
          end;
        end;
      $20, $21, $22, $23, $24:
        begin
          BT := Code[P];
          if BT >= $80 then
            Hot := False
          else
          begin
            Inc(P);
            K := BT;
            case Op of
              $20:
                if S >= WasmStackMax then
                  T := wtStack
                else
                begin
                  Stk[S] := Stk[Base + K];
                  Inc(S);
                  { злиття двох інструкцій в одну диспетчеризацію: паливо знімається за обидві,
                    а коли його не вистачає на другу, вона виконується звичайним шляхом }
                  if (Fl > 1) and (S < WasmStackMax) and (Code[P] = $20) and (Code[P + 1] < $80) then
                  begin
                    Stk[S] := Stk[Base + Code[P + 1]];
                    Inc(S);
                    Inc(P, 2);
                    Dec(Fl);
                  end
                  else if (Fl > 1) and (S < WasmStackMax) and (Code[P] = $41) and (Code[P + 1] < $40) then
                  begin
                    Stk[S] := Code[P + 1];
                    Inc(S);
                    Inc(P, 2);
                    Dec(Fl);
                  end;
                end;
              $21:
                if S <= OpBase then
                  T := wtStack
                else
                begin
                  Dec(S);
                  Stk[Base + K] := Stk[S];
                end;
              $22:
                if S <= OpBase then
                  T := wtStack
                else
                  Stk[Base + K] := Stk[S - 1];
              $23:
                if S >= WasmStackMax then
                  T := wtStack
                else if I.M.Globals[K].Ty = 0 then
                  T := wtFloat
                else
                begin
                  Stk[S] := I.Globals[K];
                  Inc(S);
                end;
              $24:
                if S <= OpBase then
                  T := wtStack
                else if I.M.Globals[K].Ty = 0 then
                  T := wtFloat
                else
                begin
                  Dec(S);
                  I.Globals[K] := Stk[S];
                end;
            end;
          end;
        end;
      $41:
        begin
          BT := Code[P];
          if BT >= $80 then
            Hot := False
          else
          begin
            Inc(P);
            if (BT and $40) <> 0 then
              Q := QWord(LongWord(LongInt(BT) - 128))
            else
              Q := BT;
            if S >= WasmStackMax then
              T := wtStack
            else
            begin
              Stk[S] := Q;
              Inc(S);
            end;
          end;
        end;
      $45, $50:
        if S <= OpBase then
          T := wtStack
        else
        begin
          A := Stk[S - 1];
          if Op = $45 then
            A := A and $FFFFFFFF;
          if A = 0 then
            Stk[S - 1] := 1
          else
            Stk[S - 1] := 0;
        end;
      $46..$4F, $51..$5A:
        if S - 2 < OpBase then
          T := wtStack
        else
        begin
          B := Stk[S - 1];
          A := Stk[S - 2];
          Dec(S);
          if Op <= $4F then
            Stk[S - 1] := CmpOp(Op - $46, A, B, False)
          else
            Stk[S - 1] := CmpOp(Op - $51, A, B, True);
        end;
      $6A, $6B, $6C, $71, $72, $73, $7C, $7D, $7E, $83, $84, $85:
        if S - 2 < OpBase then
          T := wtStack
        else
        begin
          B := Stk[S - 1];
          A := Stk[S - 2];
          case Op of
            $6A: Q := (A + B) and $FFFFFFFF;
            $6B: Q := (A - B) and $FFFFFFFF;
            $6C: Q := (A * B) and $FFFFFFFF;
            $71, $83: Q := A and B;
            $72, $84: Q := A or B;
            $73, $85: Q := A xor B;
            $7C: Q := A + B;
            $7D: Q := A - B;
          else
            Q := A * B;
          end;
          if (Fl > 1) and (Code[P] = $21) and (Code[P + 1] < $80) then
          begin
            { арифметика й local.set разом }
            Dec(S, 2);
            Stk[Base + Code[P + 1]] := Q;
            Inc(P, 2);
            Dec(Fl);
          end
          else
          begin
            Dec(S);
            Stk[S - 1] := Q;
          end;
        end;
{$IFDEF ENDIAN_LITTLE}
      $28, $29:
        begin
          Sz := 4;
          if Op = $29 then
            Sz := 8;
          if (Code[P] >= $80) or (Code[P + 1] >= $80) then
            Hot := False
          else if S <= OpBase then
            T := wtStack
          else
          begin
            Inc(P, 2);
            Addr := 0;
            if Int64(Stk[S - 1] and $FFFFFFFF) + Int64(Code[P - 1]) + Sz > Length(I.Mem) then
              T := wtMemory
            else
            begin
              Addr := LongInt((Stk[S - 1] and $FFFFFFFF) + Code[P - 1]);
              if Sz = 4 then
                Stk[S - 1] := PLongWord(@I.Mem[Addr + 1])^
              else
                Stk[S - 1] := PQWord(@I.Mem[Addr + 1])^;
            end;
          end;
        end;
      $36, $37:
        begin
          Sz := 4;
          if Op = $37 then
            Sz := 8;
          if (Code[P] >= $80) or (Code[P + 1] >= $80) then
            Hot := False
          else if S - 2 < OpBase then
            T := wtStack
          else
          begin
            Inc(P, 2);
            if Int64(Stk[S - 2] and $FFFFFFFF) + Int64(Code[P - 1]) + Sz > Length(I.Mem) then
              T := wtMemory
            else
            begin
              Addr := LongInt((Stk[S - 2] and $FFFFFFFF) + Code[P - 1]);
              if Sz = 4 then
                PLongWord(@I.Mem[Addr + 1])^ := LongWord(Stk[S - 1])
              else
                PQWord(@I.Mem[Addr + 1])^ := Stk[S - 1];
              Dec(S, 2);
            end;
          end;
        end;
{$ENDIF}
    else
      Hot := False;
    end;
    if not Hot then
    begin
    OpPos := P - 1;
    Pc := P;
    I.SP := S;
    I.Fuel := Fl;
    case Op of
      $00: T := wtUnreachable;
      $01: ;
      $02, $03:
        begin
          BT := Code[Pc];
          Inc(Pc);
          if Op = $02 then
            PushLabel(0, I.M.JEnd[OpPos] + 1, Ord(BT <> $40))
          else
            PushLabel(1, Pc, 0);
        end;
      $04:
        begin
          BT := Code[Pc];
          Inc(Pc);
          X := LongWord(Pop);
          if T = wtNone then
          begin
            if X <> 0 then
              PushLabel(0, I.M.JEnd[OpPos] + 1, Ord(BT <> $40))
            else if I.M.JElse[OpPos] >= 0 then
            begin
              PushLabel(0, I.M.JEnd[OpPos] + 1, Ord(BT <> $40));
              Pc := I.M.JElse[OpPos] + 1;
            end
            else
              Pc := I.M.JEnd[OpPos] + 1;
          end;
        end;
      $05:
        begin
          Dec(I.LP);
          Pc := I.M.JEnd[OpPos] + 1;
        end;
      $0B:
        begin
          if I.LP - 1 = LBase then
            Finish
          else
            Dec(I.LP);
        end;
      $0C:
        begin
          N := LongInt(U32);
          Tgt := I.LP - 1 - N;
          { швидкий шлях: перехід без значень на мітку тієї самої функції }
          if (Tgt > LBase) and (Tgt < I.LP) and (I.Labels[Tgt].Arity = 0)
            and (I.SP >= I.Labels[Tgt].Height) then
          begin
            I.SP := I.Labels[Tgt].Height;
            Pc := I.Labels[Tgt].Cont;
            if I.Labels[Tgt].Kind = 1 then
              I.LP := Tgt + 1
            else
              I.LP := Tgt;
          end
          else
            Branch(N);
        end;
      $0D:
        begin
          N := LongInt(U32);
          if I.SP <= OpBase then
            T := wtStack
          else
          begin
            Dec(I.SP);
            if LongWord(I.Stack[I.SP]) <> 0 then
            begin
              Tgt := I.LP - 1 - N;
              if (Tgt > LBase) and (Tgt < I.LP) and (I.Labels[Tgt].Arity = 0)
                and (I.SP >= I.Labels[Tgt].Height) then
              begin
                I.SP := I.Labels[Tgt].Height;
                Pc := I.Labels[Tgt].Cont;
                if I.Labels[Tgt].Kind = 1 then
                  I.LP := Tgt + 1
                else
                  I.LP := Tgt;
              end
              else
                Branch(N);
            end;
          end;
        end;
      $0E:
        begin
          Cnt := LongInt(U32);
          X := LongWord(Pop);
          Tgt := 0;
          for K := 0 to Cnt do
          begin
            N := LongInt(U32);
            if ((K < Cnt) and (LongWord(K) = X)) or ((K = Cnt) and (X >= LongWord(Cnt))) then
              Tgt := N;
          end;
          if T = wtNone then
            Branch(Tgt);
        end;
      $0F: Branch(I.LP - 1 - LBase);
      $10:
        begin
          K := LongInt(U32);
          if not TryExecLeafI32Add(K) then
            T := Exec(I, K);
        end;
      $11:
        begin
          K := LongInt(U32);
          Inc(Pc);
          X := LongWord(Pop);
          if T = wtNone then
          begin
            if X >= LongWord(Length(I.M.Table)) then
              T := wtIndex
            else if I.M.Table[X] < 0 then
              T := wtIndex
            else if not SameSig(FuncTy(I.M, I.M.Table[X]), I.M.Types[K]) then
              T := wtSig
            else
              T := Exec(I, I.M.Table[X]);
          end;
        end;
      $1A: Pop;
      $1B:
        begin
          X := LongWord(Pop);
          B := Pop;
          A := Pop;
          if T = wtNone then
          begin
            if X <> 0 then
              Push(A)
            else
              Push(B);
          end;
        end;
      $20:
        begin
          BT := Code[Pc];
          if BT < $80 then
          begin
            K := BT;
            Inc(Pc);
          end
          else
            K := LongInt(U32);
          if I.SP >= WasmStackMax then
            T := wtStack
          else
          begin
            I.Stack[I.SP] := I.Stack[Base + K];
            Inc(I.SP);
          end;
        end;
      $21:
        begin
          BT := Code[Pc];
          if BT < $80 then
          begin
            K := BT;
            Inc(Pc);
          end
          else
            K := LongInt(U32);
          if I.SP <= OpBase then
            T := wtStack
          else
          begin
            Dec(I.SP);
            I.Stack[Base + K] := I.Stack[I.SP];
          end;
        end;
      $22:
        begin
          BT := Code[Pc];
          if BT < $80 then
          begin
            K := BT;
            Inc(Pc);
          end
          else
            K := LongInt(U32);
          if I.SP <= OpBase then
            T := wtStack
          else
            I.Stack[Base + K] := I.Stack[I.SP - 1];
        end;
      $23:
        begin
          K := LongInt(U32);
          if I.M.Globals[K].Ty = 0 then
            T := wtFloat
          else
            Push(I.Globals[K]);
        end;
      $24:
        begin
          K := LongInt(U32);
          A := Pop;
          if T = wtNone then
          begin
            if I.M.Globals[K].Ty = 0 then
              T := wtFloat
            else
              I.Globals[K] := A;
          end;
        end;
      $28, $29, $2C..$35:
        begin
          Sz := MemSize(Op);
          Addr := MemAddr(Sz, False, V64);
          if T = wtNone then
          begin
            Q := LoadN(Addr, Sz);
            case Op of
              $2C, $2E: Q := SExt(Q, Sz * 8) and $FFFFFFFF;
              $30, $32, $34: Q := SExt(Q, Sz * 8);
            end;
            Push(Q);
          end;
        end;
      $36, $37, $3A..$3E:
        begin
          Sz := MemSize(Op);
          Addr := MemAddr(Sz, True, V64);
          if T = wtNone then
            StoreN(Addr, Sz, V64);
        end;
      $3F:
        begin
          Inc(Pc);
          Push(QWord(I.Pages));
        end;
      $40:
        begin
          Inc(Pc);
          A := Pop and $FFFFFFFF;
          if T = wtNone then
          begin
            if Int64(I.Pages) + Int64(A) <= I.MaxPages then
            begin
              SetLength(I.Mem, (I.Pages + LongInt(A)) * WasmPage);
              Push(QWord(I.Pages));
              Inc(I.Pages, LongInt(A));
            end
            else
              Push($FFFFFFFF);
          end;
        end;
      $FC:
        begin
          { bulk memory: RTL для wasip1 будує memcpy/memset на memory.copy
            і memory.fill. Порядок операндів на стеку — як у специфікації:
            [dest, src, len] і [dest, value, len]. }
          K := LongInt(U32);
          case K of
            $0A:
              begin
                { memory.copy dst, src: іміденти йдуть у потоці, тож Pc
                  мусить переступити обидва, інакше наступний байт
                  виконався б як опкод. }
                Tgt := LongInt(U32);
                Tgt := LongInt(U32);
                N := LongInt(Pop);          { len }
                Q := Pop;                   { src }
                A := Pop;                   { dest }
                if T = wtNone then
                begin
                  if (Int64(A) + N > Length(I.Mem)) or
                     (Int64(Q) + N > Length(I.Mem)) then
                    T := wtMemory
                  else if N > 0 then
                    Move(I.Mem[LongInt(Q) + 1], I.Mem[LongInt(A) + 1], N);
                end;
              end;
            $0B:
              begin
                Tgt := LongInt(U32);        { mem }
                N := LongInt(Pop);          { len }
                B := Pop and $FF;           { значення байта }
                A := Pop;                   { dest }
                if T = wtNone then
                begin
                  if Int64(A) + N > Length(I.Mem) then
                    T := wtMemory
                  else if N > 0 then
                    FillChar(I.Mem[LongInt(A) + 1], N, Byte(B));
                end;
              end;
            $09: Tgt := LongInt(U32);       { data.drop: сегменти тримаємо }
          else
            T := wtUnreachable;
          end;
        end;
      $41:
        begin
          BT := Code[Pc];
          if BT < $80 then
          begin
            Inc(Pc);
            if (BT and $40) <> 0 then
              Q := QWord(LongWord(LongInt(BT) - 128))
            else
              Q := BT;
          end
          else
            Q := QWord(LongWord(S32));
          if I.SP >= WasmStackMax then
            T := wtStack
          else
          begin
            I.Stack[I.SP] := Q;
            Inc(I.SP);
          end;
        end;
      $42: Push(S64);
      $45, $50:
        begin
          if I.SP <= OpBase then
            T := wtStack
          else
          begin
            A := I.Stack[I.SP - 1];
            if Op = $45 then
              A := A and $FFFFFFFF;
            if A = 0 then
              I.Stack[I.SP - 1] := 1
            else
              I.Stack[I.SP - 1] := 0;
          end;
        end;
      $46..$4F, $51..$5A:
        begin
          if I.SP - 2 < OpBase then
            T := wtStack
          else
          begin
            B := I.Stack[I.SP - 1];
            A := I.Stack[I.SP - 2];
            Dec(I.SP);
            if Op <= $4F then
              I.Stack[I.SP - 1] := CmpOp(Op - $46, A, B, False)
            else
              I.Stack[I.SP - 1] := CmpOp(Op - $51, A, B, True);
          end;
        end;
      $67..$69, $79..$7B:
        begin
          A := Pop;
          if T = wtNone then
          begin
            if Op <= $69 then
              Push(UnOp(Op - $67, A, False))
            else
              Push(UnOp(Op - $79, A, True));
          end;
        end;
      $6A..$78, $7C..$8A:
        begin
          if I.SP - 2 < OpBase then
            T := wtStack
          else
          begin
            B := I.Stack[I.SP - 1];
            A := I.Stack[I.SP - 2];
            case Op of
              $6A: Q := (A + B) and $FFFFFFFF;
              $6B: Q := (A - B) and $FFFFFFFF;
              $6C: Q := (A * B) and $FFFFFFFF;
              $71: Q := A and B;
              $72: Q := A or B;
              $73: Q := A xor B;
              $7C: Q := A + B;
              $7D: Q := A - B;
              $7E: Q := A * B;
              $83: Q := A and B;
              $84: Q := A or B;
              $85: Q := A xor B;
            else
              if Op <= $78 then
                T := BinOp(Op - $6A, A, B, False, Q)
              else
                T := BinOp(Op - $7C, A, B, True, Q);
            end;
            if T = wtNone then
            begin
              Dec(I.SP);
              I.Stack[I.SP - 1] := Q;
            end;
          end;
        end;
      $A7:
        begin
          A := Pop;
          Push(A and $FFFFFFFF);
        end;
      $AC:
        begin
          A := Pop;
          Push(SExt(A and $FFFFFFFF, 32));
        end;
      $AD:
        begin
          A := Pop;
          Push(A and $FFFFFFFF);
        end;
      $C0:
        begin
          A := Pop;
          Push(SExt(A, 8) and $FFFFFFFF);
        end;
      $C1:
        begin
          A := Pop;
          Push(SExt(A, 16) and $FFFFFFFF);
        end;
      $C2:
        begin
          A := Pop;
          Push(SExt(A, 8));
        end;
      $C3:
        begin
          A := Pop;
          Push(SExt(A, 16));
        end;
      $C4:
        begin
          A := Pop;
          Push(SExt(A, 32));
        end;
    else
      T := wtIndex;
    end;
    P := Pc;
    S := I.SP;
    Fl := I.Fuel;
    end;
  end;
  I.SP := S;
  I.Fuel := Fl;
  Exec := T;
end;

function WasmInvoke(var I: TWasmInst; Fn: LongInt; const Args: array of QWord;
  var Res: QWord; var HasRes: Boolean): TWasmTrap;
var
  K, NImp: LongInt;
  Ty: TWasmFuncType;
begin
  Res := 0;
  HasRes := False;
  NImp := Length(I.M.Imports);
  if (Fn < 0) or (Fn >= NImp + Length(I.M.Funcs)) then
  begin
    WasmInvoke := wtIndex;
    Exit;
  end;
  Ty := FuncTy(I.M, Fn);
  if Length(Args) <> Ty.NP then
  begin
    WasmInvoke := wtIndex;
    Exit;
  end;
  I.SP := 0;
  I.LP := 0;
  I.Depth := 0;
  for K := 0 to High(Args) do
  begin
    if Ty.P[K] = $7F then
      I.Stack[I.SP] := Args[K] and $FFFFFFFF
    else
      I.Stack[I.SP] := Args[K];
    Inc(I.SP);
  end;
  WasmInvoke := Exec(I, Fn);
  if (WasmInvoke = wtNone) and (Ty.NR = 1) and (I.SP > 0) then
  begin
    Res := I.Stack[I.SP - 1];
    HasRes := True;
  end;
end;

end.
