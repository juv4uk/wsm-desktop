{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Перев╕ря╓ PBM досл╕дження ze16: заголовок P1, розм╕р 50x16, лише 0/1,
  к╕льк╕сть п╕ксел╕в ╕ чорнило в трьох смугах. Зам╕ню╓ awk у раннер╕. }
program wsm_pbm_check;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes;

const
  WantW = 50;
  WantH = 16;
  WantInk: array[0..2] of LongInt = (65, 70, 83);

var
  Fails: LongInt;

procedure Fail(const Text: string);
begin
  Inc(Fails);
  WriteLn(StdErr, 'FAIL: ', Text);
end;

var
  Lines: TStringList;
  I, J, K, N, W, H, Rows, Cells, Column: LongInt;
  Row: string;
  V: LongInt;
  Ink: array[0..2] of LongInt;
  TokenStart: LongInt;
begin
  Fails := 0;
  if ParamCount <> 1 then
  begin
    WriteLn(StdErr, 'usage: wsm-pbm-check FILE.pbm');
    Halt(2);
  end;

  Lines := TStringList.Create;
  try
    try
      Lines.LoadFromFile(ParamStr(1));
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'FAIL: не вдалося прочитати ', ParamStr(1), ': ', E.Message);
        Halt(1);
      end;
    end;

    N := 0;
    W := 0;
    H := 0;
    Rows := 0;
    Cells := 0;
    Ink[0] := 0; Ink[1] := 0; Ink[2] := 0;

    for I := 0 to Lines.Count - 1 do
    begin
      Row := Trim(Lines[I]);
      if (Row = '') or (Row[1] = '#') then
        Continue;
      Inc(N);
      if N = 1 then
      begin
        if Row <> 'P1' then
        begin
          Fail('заголовок ' + Row);
          Break;
        end;
        Continue;
      end;
      if N = 2 then
      begin
        J := Pos(' ', Row);
        if J = 0 then
        begin
          Fail('розм╕р ма╓ м╕стити ширину ╕ висоту');
          Break;
        end;
        W := StrToIntDef(Copy(Row, 1, J - 1), -1);
        H := StrToIntDef(Trim(Copy(Row, J + 1, Length(Row))), -1);
        if (W <> WantW) or (H <> WantH) then
        begin
          Fail(Format('розм╕р %dx%d', [W, H]));
          Break;
        end;
        Continue;
      end;

      Inc(Rows);
      Column := 0;
      K := 1;
      while K <= Length(Row) do
      begin
        while (K <= Length(Row)) and (Row[K] in [' ', #9]) do
          Inc(K);
        TokenStart := K;
        while (K <= Length(Row)) and not (Row[K] in [' ', #9]) do
          Inc(K);
        if K > TokenStart then
        begin
          V := StrToIntDef(Copy(Row, TokenStart, K - TokenStart), -1);
          if (V <> 0) and (V <> 1) then
          begin
            Fail('значення ' + IntToStr(V));
            Break;
          end;

          Inc(Cells);
          if Column <= 15 then
            Inc(Ink[0], V)
          else if (Column >= 17) and (Column <= 32) then
            Inc(Ink[1], V)
          else if Column >= 34 then
            Inc(Ink[2], V)
          else if V <> 0 then
            Fail('чорнило у пром╕жку, колонка ' + IntToStr(Column));

          Inc(Column);
        end;
      end;

      if Column <> WantW then
        Fail(Format('п╕ксел╕в у рядку %d: %d зам╕сть %d',
          [Rows, Column, WantW]));
    end;

    if Rows <> WantH then
      Fail('рядк╕в ' + IntToStr(Rows));
    if Cells <> WantW * WantH then
      Fail('п╕ксел╕в ' + IntToStr(Cells));
    if (Ink[0] <> WantInk[0]) or (Ink[1] <> WantInk[1]) or (Ink[2] <> WantInk[2]) then
      Fail(Format('чорнило %d,%d,%d', [Ink[0], Ink[1], Ink[2]]));
  finally
    Lines.Free;
  end;

  if Fails = 0 then
    WriteLn(Format('ZE_16X16_PBM_OK чорнило %d,%d,%d', [Ink[0], Ink[1], Ink[2]]))
  else
    WriteLn(StdErr, Fails, ' збо╖в');
  Halt(Fails);
end.
