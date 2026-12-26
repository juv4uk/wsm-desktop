{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вимір відхилення від "простої підмножини" Паскаля.

  Ідея: системний код має обходитися без класів, винятків,
  керованих рядків і динамічних масивів - щоб компілятор не
  підставляв за тебе прихований рантайм.

  Поточний код цьому не відповідає. Тому тут не заборона, а
  ратчет: числа зафіксовані в pascal-subset-baseline.txt, і
  перевірка падає, якщо якесь із них ВИРОСЛО. Зменшувати можна
  завжди.

  Використання: wsm-pascal-subset КАТАЛОГ БАЗОВИЙ_ПЕРЕЛІК }

program wsm_pascal_subset;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, cwstring;

const
  { Порядок і назви мусять збігатися з базовим переліком. }
  MAXK = 5;
  Keys: array[0..MAXK - 1] of string =
    ('string', 'array of', 'try', 'TStringList', 'class');

type
  TCounts = array[0..MAXK - 1] of LongInt;

function CountWord(const Text, Word: string): LongInt;
var
  P, I: LongInt;
  Before, After: Char;
  Ok: Boolean;
begin
  Result := 0;
  if Word = '' then Exit;
  P := Pos(Word, Text);
  while P > 0 do
  begin
    Ok := True;
    if P > 1 then
    begin
      Before := Text[P - 1];
      if Before in ['a'..'z', 'A'..'Z', '0'..'9', '_'] then Ok := False;
    end;
    I := P + Length(Word);
    if Ok and (I <= Length(Text)) then
    begin
      After := Text[I];
      if After in ['a'..'z', 'A'..'Z', '0'..'9', '_'] then Ok := False;
    end;
    if Ok then Inc(Result);
    P := Pos(Word, Text, P + 1);
  end;
end;

{ Скільки разів трапляється 'string[' - обмежений shortstring.
  CountWord тут не годиться: після '[' стоїть цифра, і перевірка межі
  слова вважала б це продовженням ідентифікатора. Межа перевіряється
  лише спереду. }
function CountBoundedString(const Text: string): LongInt;
var
  P, I: LongInt;
begin
  Result := 0;
  P := Pos('string[', Text);
  while P > 0 do
  begin
    if (P = 1) or not (Text[P - 1] in ['a'..'z', 'A'..'Z', '0'..'9', '_']) then
      Inc(Result);
    I := P + 7;
    P := Pos('string[', Text, I);
  end;
end;

function CountInFile(const Path: string; var C: TCounts): Boolean;
var
  F: TStringList;
  i, k: LongInt;
  Line, Low_: string;
begin
  Result := True;
  F := TStringList.Create;
  try
    try
      F.LoadFromFile(Path);
    except
      Exit(False);
    end;
    for i := 0 to F.Count - 1 do
    begin
      Line := F[i];
      Low_ := LowerCase(Line);
      for k := 0 to MAXK - 1 do
      begin
        { Рахуємо входження підрядка; для 'class' відсікаємо
          'class of' не потрібно - рахуємо як є.

          Для 'string' віднімаємо обмежені shortstring: 'string[63]' - це
          стала довжина, а не керований рядок, і саме її підмножина й
          дозволяє. Інакше ратчет карав би за те, чого вимагає. }
        if Keys[k] = 'string' then
          Inc(C[k], CountWord(Low_, 'string') - CountBoundedString(Low_))
        else
          Inc(C[k], CountWord(Low_, LowerCase(Keys[k])));
      end;
    end;
  finally
    F.Free;
  end;
end;

var
  SR: TSearchRec;
  Current, Base: TCounts;
  Seen: array[0..MAXK - 1] of Boolean;
  F: TStringList;
  k, i, Grew, DupKeys: LongInt;
  Parts: TStringList;
begin
  if ParamCount < 2 then
  begin
    WriteLn('Використання: wsm-pascal-subset КАТАЛОГ БАЗОВИЙ_ПЕРЕЛІК');
    Halt(2);
  end;

  for k := 0 to MAXK - 1 do Current[k] := 0;

  if FindFirst(IncludeTrailingPathDelimiter(ParamStr(1)) + '*.pas', faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Attr and faDirectory) = 0 then
        CountInFile(IncludeTrailingPathDelimiter(ParamStr(1)) + SR.Name, Current);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;

  { Базовий перелік: рядки виду "string=1407". }
  for k := 0 to MAXK - 1 do Base[k] := 0;
  for k := 0 to MAXK - 1 do Seen[k] := False;
  DupKeys := 0;
  F := TStringList.Create;
  Parts := TStringList.Create;
  try
    F.LoadFromFile(ParamStr(2));
    for i := 0 to F.Count - 1 do
    begin
      Parts.Clear;
      Parts.Delimiter := '=';
      Parts.StrictDelimiter := True;
      Parts.DelimitedText := Trim(F[i]);
      if Parts.Count = 2 then
        for k := 0 to MAXK - 1 do
          if Parts[0] = Keys[k] then
          begin
            { Повтор ключа в базі: друге значення тихо перекриває перше,
              і ратчет починає міряти не те, що написано вище в файлі.
              Називаємо вголос - тихої підміни тут бути не має. }
            if Seen[k] then
            begin
              WriteLn('::warning::', Keys[k],
                ' зустрічається в базі двічі - беру останнє значення');
              Inc(DupKeys);
            end;
            Seen[k] := True;
            Base[k] := StrToIntDef(Parts[1], 0);
          end;
    end;
  finally
    F.Free; Parts.Free;
  end;

  Grew := 0;
  for k := 0 to MAXK - 1 do
  begin
    WriteLn(Format('%-12s %5d  (база %5d)', [Keys[k], Current[k], Base[k]]));
    if Current[k] > Base[k] then
    begin
      WriteLn('::error::', Keys[k], ' стало більше за базу (',
        Current[k], ' > ', Base[k], ') - підмножина має лише звужуватися');
      Inc(Grew);
    end;
  end;

  if Grew > 0 then Halt(1);
  WriteLn('підмножина: відхилення не зросло');
end.
