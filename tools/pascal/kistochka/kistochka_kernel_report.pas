{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Скільки файлів ядра Кісточка розбирає — і на чому саме падає.

  Міряє, а не вирішує: для кожного файлу каталогу друкує результат і,
  якщо відмова, код і рядок. Дає число, на яке можна спертися, коли
  вирішувати про резолвер `uses`.

  Використання: kistochka-kernel-report КАТАЛОГ }

program kistochka_kernel_report;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, kistochka_parser;

var
  Ok, Bad: LongInt;
  ByCode: array[0..7] of LongInt;
  F: TStringList;

procedure OneFile(const Path: string);
var
  E: TParseError;
begin
  F := TStringList.Create;
  try
    F.LoadFromFile(Path);
    if ParseSource(PChar(F.Text), Length(F.Text), E) then
      Inc(Ok)
    else
    begin
      Inc(Bad);
      if Ord(E.Code) <= 7 then Inc(ByCode[Ord(E.Code)]);
      WriteLn(Format('  %-24s код %d, рядок %d: %s',
        [ExtractFileName(Path), Ord(E.Code), E.Line,
         Copy(F[E.Line - 1], 1, 40)]));
    end;
  finally
    F.Free;
  end;
end;

var
  SR: TSearchRec;
  I: LongInt;
begin
  if ParamCount < 1 then
  begin
    WriteLn('Використання: kistochka-kernel-report КАТАЛОГ');
    Halt(2);
  end;

  Ok := 0; Bad := 0;
  for I := 0 to 7 do ByCode[I] := 0;

  WriteLn('== Кісточка на файлах ядра ==');
  { Ядро складається з .pas І .lpr: wsm_kernel.lpr — точка входу.
    Раніше міряли лише .pas і недорахували один файл із 21. }
  { Ядро складається з .pas І .lpr: wsm_kernel.lpr — точка входу.
    Раніше міряли лише .pas і недорахували один файл із 21. }
  if FindFirst(IncludeTrailingPathDelimiter(ParamStr(1)) + '*.pas',
               faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Attr and faDirectory) = 0 then
        OneFile(IncludeTrailingPathDelimiter(ParamStr(1)) + SR.Name);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
  if FindFirst(IncludeTrailingPathDelimiter(ParamStr(1)) + '*.lpr',
               faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Attr and faDirectory) = 0 then
        OneFile(IncludeTrailingPathDelimiter(ParamStr(1)) + SR.Name);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
  if FindFirst(IncludeTrailingPathDelimiter(ParamStr(1)) + '*.lpr',
               faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Attr and faDirectory) = 0 then
        OneFile(IncludeTrailingPathDelimiter(ParamStr(1)) + SR.Name);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;

  WriteLn;
  WriteLn(Format('розібрано: %d, відмов: %d', [Ok, Bad]));
  WriteLn(Format('  peLexical=%d peForbidden=%d peUnexpected=%d',
    [ByCode[1], ByCode[2], ByCode[3]]));
  if Bad > 0 then Halt(1);
end.
