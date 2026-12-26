{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  wsm_wasi_float_check: звіт про float у готовому WASI-модулі (задача #3011).

  Рушій vy_wasm виконує лише i32/i64 (ADR 0046), але закріплений FPC RTL для
  wasip1 кладе в модуль float-типи й float-опкоди. Через це гейт "у модулі
  немає float" на стоковому RTL недосяжний, і питання не в тому, чи є float, а
  в тому, чи він досяжний від старту й експортів.

  Інструмент читає .wasm і друкує:
    * скільки в таблиці типів сигнатур із f32/f64 (і референсних типів);
    * у скількох тілах є float-опкоди;
    * скільки з цих тіл статично досяжні від _start та експортів-функцій.

  Без --strict це звіт (exit 0). З --strict інструмент падає, якщо досяжне
  тіло містить float-опкод - саме цей режим має стати обов'язковим після
  тримінгу float із RTL у піні, а не раніше: інакше гейт вічно червоний і його
  почнуть вимикати.
}
program wsm_wasi_float_check;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}

uses
  SysUtils, Classes;

type
  TBytes = array of Byte;
  TReach = array of Boolean;

  TTypeInfo = record
    HasFloat: Boolean;
  end;

  TBodyInfo = record
    Start, Stop: LongInt;
    FloatOps: array of Byte;
    Calls: array of LongInt;
  end;

  TExportInfo = record
    Name: string;
    Index: LongInt;
  end;

  TModule = record
    Types: array of TTypeInfo;
    ImportType: array of LongInt;
    FuncType: array of LongInt;
    Bodies: array of TBodyInfo;
    ExportList: array of TExportInfo;
    StartFunc: LongInt;
    HasStart: Boolean;
  end;

var
  Data: TBytes;
  M: TModule;
  Failures: LongInt = 0;

procedure Fail(const Text: string);
begin
  WriteLn(StdErr, 'wsm-wasi-float-check: ', Text);
  Halt(2);
end;

procedure LoadFile(const Path: string);
var
  F: TFileStream;
begin
  if not FileExists(Path) then
    Fail('немає файлу: ' + Path);
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Data, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Data[0], F.Size);
  finally
    F.Free;
  end;
  if (Length(Data) < 8) or (Data[0] <> $00) or (Data[1] <> $61) or
     (Data[2] <> $73) or (Data[3] <> $6D) then
    Fail('це не wasm-модуль: ' + Path);
end;

function ReadU32(var P: LongInt): LongWord;
var
  B: Byte;
  Sh: LongInt;
begin
  Result := 0;
  Sh := 0;
  repeat
    if P >= Length(Data) then
      Fail('LEB128 обірвався');
    B := Data[P];
    Inc(P);
    Result := Result or (LongWord(B and $7F) shl Sh);
    Inc(Sh, 7);
  until (B and $80) = 0;
end;

function FloatOp(Op: Byte): Boolean;
begin
  { 0xAC і 0xAD - це i64.extend_i32_s/u, цілочисельні: їх тут бути не повинно. }
  Result := (Op = $2A) or (Op = $2B) or (Op = $38) or (Op = $39) or
    (Op = $43) or (Op = $44) or ((Op >= $5B) and (Op <= $66)) or
    ((Op >= $8B) and (Op <= $A6)) or (Op = $A8) or (Op = $A9) or
    (Op = $AA) or (Op = $AB) or ((Op >= $AE) and (Op <= $BF));
end;

function FloatValType(Code: Byte): Boolean;
begin
  Result := (Code = $7C) or (Code = $7D);
end;

procedure AddFloatOp(BodyIndex: LongInt; Op: Byte);
var
  N: LongInt;
begin
  N := Length(M.Bodies[BodyIndex].FloatOps);
  SetLength(M.Bodies[BodyIndex].FloatOps, N + 1);
  M.Bodies[BodyIndex].FloatOps[N] := Op;
end;

procedure AddCall(BodyIndex: LongInt; Target: LongInt);
var
  N: LongInt;
begin
  N := Length(M.Bodies[BodyIndex].Calls);
  SetLength(M.Bodies[BodyIndex].Calls, N + 1);
  M.Bodies[BodyIndex].Calls[N] := Target;
end;

procedure ScanBody(BodyIndex: LongInt);
var
  P, Stop, Cnt, I, Depth: LongInt;
  Op, Sub: Byte;
  Target: LongWord;
begin
  P := M.Bodies[BodyIndex].Start;
  Stop := M.Bodies[BodyIndex].Stop;
  Cnt := LongInt(ReadU32(P));
  for I := 1 to Cnt do
  begin
    ReadU32(P);          { кількість локальних }
    Inc(P);              { код типу локальної }
  end;
  while P < Stop do
  begin
    Op := Data[P];
    Inc(P);
    if FloatOp(Op) then
      AddFloatOp(BodyIndex, Op);
    case Op of
      $00, $01, $05, $0B, $0F, $1A, $1B, $D1: ;
      $02, $03, $04: Inc(P);
      $0C, $0D: ReadU32(P);
      $0E:
        begin
          Cnt := LongInt(ReadU32(P));
          for I := 0 to Cnt do
            ReadU32(P);
        end;
      $10:
        begin
          Target := ReadU32(P);
          AddCall(BodyIndex, LongInt(Target));
        end;
      $11:
        begin
          ReadU32(P);
          Inc(P);
        end;
      $1C:
        begin
          Cnt := LongInt(ReadU32(P));
          Inc(P, Cnt);
        end;
      $20, $21, $22, $23, $24, $25, $26: ReadU32(P);
      $28, $29, $2C..$35, $36, $37, $3A..$3E:
        begin
          ReadU32(P);
          ReadU32(P);
        end;
      $3F, $40: Inc(P);
      $41, $42: ReadU32(P);
      $43: Inc(P, 4);
      $44: Inc(P, 8);
      $D0, $D2: ReadU32(P);
      $FC:
        begin
          Sub := Byte(ReadU32(P));
          case Sub of
            8:
              begin
                ReadU32(P);
                Inc(P);
              end;
            9: ReadU32(P);
            10: Inc(P, 2);
            11: Inc(P);
            12: ReadU32(P);
          end;
        end;
    end;
  end;
  { Захисна перевірка: якщо декодер розійшовся з довжиною тіла, це помилка
    інструмента, а не модуля - і мовчати про неї не можна. }
  if P <> Stop then
    Fail(Format('тіло %d: декодер вийшов за межі (%d <> %d)',
      [BodyIndex, P, Stop]));
end;

procedure ParseModule;
var
  P, SectionEnd, SectionId, I, J, Cnt: LongInt;
  Size: LongWord;
  Kind: Byte;
  NameLen: LongInt;
  Name: string;
  CodeCount: LongInt;
begin
  P := 8;
  while P < Length(Data) do
  begin
    SectionId := Data[P];
    Inc(P);
    Size := ReadU32(P);
    SectionEnd := P + LongInt(Size);
    if SectionEnd > Length(Data) then
      Fail('секція виходить за файл');
    case SectionId of
      1:
        begin
          Cnt := LongInt(ReadU32(P));
          SetLength(M.Types, Cnt);
          for I := 0 to Cnt - 1 do
          begin
            Inc(P);                       { 0x60 }
            M.Types[I].HasFloat := False;
            Cnt := LongInt(ReadU32(P));
            for J := 1 to Cnt do
            begin
              if FloatValType(Data[P]) then
                M.Types[I].HasFloat := True;
              Inc(P);
            end;
            Cnt := LongInt(ReadU32(P));
            for J := 1 to Cnt do
            begin
              if FloatValType(Data[P]) then
                M.Types[I].HasFloat := True;
              Inc(P);
            end;
          end;
        end;
      2:
        begin
          Cnt := LongInt(ReadU32(P));
          SetLength(M.ImportType, 0);
          for I := 0 to Cnt - 1 do
          begin
            NameLen := LongInt(ReadU32(P));
            Inc(P, NameLen);
            NameLen := LongInt(ReadU32(P));
            Inc(P, NameLen);
            Kind := Data[P];
            Inc(P);
            if Kind = 0 then
            begin
              J := Length(M.ImportType);
              SetLength(M.ImportType, J + 1);
              M.ImportType[J] := LongInt(ReadU32(P));
            end
            else if Kind = 1 then
            begin
              Inc(P);
              J := LongInt(ReadU32(P));
              if (J and 1) <> 0 then
                ReadU32(P);
              ReadU32(P);
            end
            else if Kind = 2 then
            begin
              J := LongInt(ReadU32(P));
              if (J and 1) <> 0 then
                ReadU32(P);
              ReadU32(P);
            end
            else
              Inc(P, 2);
          end;
        end;
      3:
        begin
          Cnt := LongInt(ReadU32(P));
          SetLength(M.FuncType, Cnt);
          for I := 0 to Cnt - 1 do
            M.FuncType[I] := LongInt(ReadU32(P));
        end;
      7:
        begin
          Cnt := LongInt(ReadU32(P));
          SetLength(M.ExportList, 0);
          for I := 0 to Cnt - 1 do
          begin
            NameLen := LongInt(ReadU32(P));
            SetLength(Name, NameLen);
            for J := 1 to NameLen do
            begin
              Name[J] := Char(Data[P]);
              Inc(P);
            end;
            Kind := Data[P];
            Inc(P);
            J := LongInt(ReadU32(P));
            if Kind = 0 then
            begin
              Cnt := Length(M.ExportList);
              SetLength(M.ExportList, Cnt + 1);
              M.ExportList[Cnt].Name := Name;
              M.ExportList[Cnt].Index := J;
            end;
          end;
        end;
      8:
        begin
          M.StartFunc := LongInt(ReadU32(P));
          M.HasStart := True;
        end;
      10:
        begin
          CodeCount := LongInt(ReadU32(P));
          SetLength(M.Bodies, CodeCount);
          for I := 0 to CodeCount - 1 do
          begin
            Size := ReadU32(P);
            M.Bodies[I].Start := P;
            M.Bodies[I].Stop := P + LongInt(Size);
            SetLength(M.Bodies[I].FloatOps, 0);
            SetLength(M.Bodies[I].Calls, 0);
            P := M.Bodies[I].Stop;
          end;
          for I := 0 to CodeCount - 1 do
            ScanBody(I);
        end;
    end;
    P := SectionEnd;
  end;
  if Length(M.Bodies) <> Length(M.FuncType) then
    Fail('кількість тіл не збігається з кількістю функцій');
end;

function Reachable: TReach;
var
  Stack: array of LongInt;
  Top, F, T, I, NImp, Total: LongInt;
begin
  NImp := Length(M.ImportType);
  Total := NImp + Length(M.FuncType);
  SetLength(Result, Total);
  for I := 0 to Total - 1 do
    Result[I] := False;
  SetLength(Stack, 0);
  Top := 0;
  if M.HasStart then
  begin
    SetLength(Stack, Top + 1);
    Stack[Top] := M.StartFunc;
    Inc(Top);
  end;
  for I := 0 to High(M.ExportList) do
  begin
    SetLength(Stack, Top + 1);
    Stack[Top] := M.ExportList[I].Index;
    Inc(Top);
  end;
  while Top > 0 do
  begin
    Dec(Top);
    F := Stack[Top];
    if (F < 0) or (F >= Total) or Result[F] then
      Continue;
    Result[F] := True;
    if F >= NImp then
      for I := 0 to High(M.Bodies[F - NImp].Calls) do
      begin
        T := M.Bodies[F - NImp].Calls[I];
        if (T >= 0) and (T < Total) and (not Result[T]) then
        begin
          SetLength(Stack, Top + 1);
          Stack[Top] := T;
          Inc(Top);
        end;
      end;
  end;
end;

var
  Strict: Boolean;
  I, NImp, FloatTypes, FloatBodies, ReachFloat: LongInt;
  Reach: TReach;
  Path: string;

begin
  Strict := False;
  Path := '';
  for I := 1 to ParamCount do
  begin
    if ParamStr(I) = '--strict' then
      Strict := True
    else if (ParamStr(I) = '--module') and (I < ParamCount) then
      Path := ParamStr(I + 1)
    else if (Copy(ParamStr(I), 1, 1) <> '-') and (Path = '') then
      Path := ParamStr(I);
  end;
  if Path = '' then
    Fail('вкажіть модуль: wsm_wasi_float_check --module build/wasi/x.wasm [--strict]');

  LoadFile(Path);
  ParseModule;
  Reach := Reachable;
  NImp := Length(M.ImportType);

  FloatTypes := 0;
  for I := 0 to High(M.Types) do
    if M.Types[I].HasFloat then
      Inc(FloatTypes);
  FloatBodies := 0;
  ReachFloat := 0;
  for I := 0 to High(M.Bodies) do
    if Length(M.Bodies[I].FloatOps) > 0 then
    begin
      Inc(FloatBodies);
      if Reach[I + NImp] then
      begin
        Inc(ReachFloat);
        WriteLn(Format('  тіло %d (функція %d): float-опкоди %d, досяжне від старту',
          [I, I + NImp, Length(M.Bodies[I].FloatOps)]));
      end;
    end;

  WriteLn(Format('%s: типів %d, з float %d; тіл %d, з float %d; досяжних float-тіл %d',
    [ExtractFileName(Path), Length(M.Types), FloatTypes, Length(M.Bodies),
     FloatBodies, ReachFloat]));

  if (ReachFloat > 0) and Strict then
  begin
    WriteLn(StdErr, 'wsm-wasi-float-check: у досяжних тілах є float-опкоди (--strict)');
    Inc(Failures);
  end;
  if Failures > 0 then
    Halt(1);
end.
