{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Корпусний прогін Кісточки: скільки справжніх файлів вона розбирає.

  Нічого не вирішує про директиви чи граматику — лише міряє. Дає
  числа для рішення: скільки файлів проходить, на чому падають інші.

  Використання: kistochka_corpus КАТАЛОГ }

program kistochka_corpus;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, kistochka_parser;

var
  Ok, Bad: LongInt;
  ByCode: array[0..7] of LongInt;
  F: TStringList;

var
  StripDirectives: Boolean = False;

{ Вирізає {$...} з рядка — щоб побачити, що лежить ЗА директивою.
  Це вимір, а не зміна лексера: сам лексер директив не приймає. }
function Strip(const S: string): string;
var
  P: LongInt;
begin
  Result := S;
  P := Pos('{$', Result);
  while P > 0 do
  begin
    Result := Copy(Result, 1, P - 1) + Copy(Result, P + 1, MaxInt);
    P := Pos('}', Result);
    if P = 0 then Break;
    Delete(Result, 1, P);
    P := Pos('{$', Result);
  end;
end;

procedure OneFile(const Path: string);
var
  E: TParseError;
  S: TStringList;
  Txt: string;
  i, Attempts: LongInt;
begin
  S := TStringList.Create;
  try
    S.LoadFromFile(Path);
    Txt := S.Text;
    if StripDirectives then
      for i := 0 to S.Count - 1 do S[i] := Strip(S[i]);
    if StripDirectives then Txt := S.Text;
    { Повторюємо розбір, вирізаючи рядок, на якому впали, — доки
      файл не пройде або не вичерпаємо спроби. Так видно, СКІЛЬКИ
      перешкод у файлі, а не лише першу. }
    Attempts := 0;
    while not ParseSource(PChar(Txt), Length(Txt), E) do
    begin
      Inc(Attempts);
      if (Attempts > 200) or (E.Line < 1) or (E.Line > S.Count) then Break;
      WriteLn(Format('  %-24s перешкода %d, рядок %d: %s',
        [ExtractFileName(Path), Attempts, E.Line,
         Copy(S[E.Line - 1], 1, 46)]));
      S[E.Line - 1] := '';
      Txt := S.Text;
    end;
    if Attempts = 0 then
      Inc(Ok)
    else
    begin
      Inc(Bad);
      if Ord(E.Code) <= 7 then Inc(ByCode[Ord(E.Code)]);
      begin
        WriteLn(Format('  %-28s код %d, рядок %d: %s',
          [ExtractFileName(Path), Ord(E.Code), E.Line,
           Copy(S[E.Line - 1], 1, 60)]));
      end;
    end;
  finally
    S.Free;
  end;
end;

var
  SR: TSearchRec;
  i: LongInt;
begin
  if ParamCount < 1 then
  begin
    WriteLn('Використання: kistochka_corpus КАТАЛОГ');
    Halt(2);
  end;

  if (ParamCount >= 2) and (ParamStr(2) = '--strip-directives') then
    StripDirectives := True;
  Ok := 0; Bad := 0;
  for i := 0 to 7 do ByCode[i] := 0;

  WriteLn('== Кісточка на реальних файлах ==');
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

  WriteLn;
  WriteLn(Format('розібрано: %d, відмов: %d', [Ok, Bad]));
  WriteLn(Format('  peLexical=%d peForbidden=%d peUnexpected=%d',
    [ByCode[1], ByCode[2], ByCode[3]]));
  if Bad > 0 then Halt(1);
end.
