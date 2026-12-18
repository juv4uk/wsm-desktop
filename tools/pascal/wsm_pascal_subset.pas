{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вим╕р в╕дхилення в╕д "просто╖ п╕дмножини" Паскаля.

  ╤дея: системний код ма╓ обходитися без клас╕в, винятк╕в,
  керованих рядк╕в ╕ динам╕чних масив╕в - щоб комп╕лятор не
  п╕дставляв за тебе прихований рантайм.

  Поточний код цьому не в╕дпов╕да╓. Тому тут не заборона, а
  ратчет: числа заф╕ксован╕ в pascal-subset-baseline.txt, ╕
  перев╕рка пада╓, якщо якесь ╕з них ВИРОСЛО. Зменшувати можна
  завжди.

  Використання: wsm-pascal-subset КАТАЛОГ БАЗОВИЙ_ПЕРЕЛ╤К }

program wsm_pascal_subset;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes;

const
  { Порядок ╕ назви мусять зб╕гатися з базовим перел╕ком. }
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

{ Ск╕льки раз╕в трапля╓ться 'string[' - обмежений shortstring.
  CountWord тут не годиться: п╕сля '[' сто╖ть цифра, ╕ перев╕рка меж╕
  слова вважала б це продовженням ╕дентиф╕катора. Межа перев╕ря╓ться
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
        { Раху╓мо входження п╕дрядка; для 'class' в╕дс╕ка╓мо
          'class of' не потр╕бно - раху╓мо як ╓.

          Для 'string' в╕дн╕ма╓мо обмежен╕ shortstring: 'string[63]' - це
          стала довжина, а не керований рядок, ╕ саме ╖╖ п╕дмножина й
          дозволя╓. ╤накше ратчет карав би за те, чого вимага╓. }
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
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': wsm-pascal-subset '#$EB#$E1#$F4#$E1#$EC#$EF#$E7' '#$E2#$E1#$FA#$EF#$F7#$E9#$EA'_'#$F0#$E5#$F2#$E5#$EC#$B6#$EB);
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

  { Базовий перел╕к: рядки виду "string=1407". }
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
            { Повтор ключа в баз╕: друге значення тихо перекрива╓ перше,
              ╕ ратчет почина╓ м╕ряти не те, що написано вище в файл╕.
              Назива╓мо вголос - тихо╖ п╕дм╕ни тут бути не ма╓. }
            if Seen[k] then
            begin
              WriteLn('::warning::', Keys[k],
                ' '#$DA#$D5#$D3#$D4#$D2#$A6#$DE#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$C2#$C1#$DA#$A6' '#$C4#$D7#$A6#$DE#$A6' '#$2D' '#$C2#$C5#$D2#$D5' '#$CF#$D3#$D4#$C1#$CE#$CE#$A4' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1);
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
    WriteLn(Format('%-12s %5d  ('#$C2#$C1#$DA#$C1' %5d)', [Keys[k], Current[k], Base[k]]));
    if Current[k] > Base[k] then
    begin
      WriteLn('::error::', Keys[k], ' '#$D3#$D4#$C1#$CC#$CF' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$DA#$C1' '#$C2#$C1#$DA#$D5' (',
        Current[k], ' > ', Base[k], ') '#$2D' '#$D0#$A6#$C4#$CD#$CE#$CF#$D6#$C9#$CE#$C1' '#$CD#$C1#$A4' '#$CC#$C9#$DB#$C5' '#$DA#$D7#$D5#$D6#$D5#$D7#$C1#$D4#$C9#$D3#$D1);
      Inc(Grew);
    end;
  end;

  if Grew > 0 then Halt(1);
  WriteLn(#$D0#$A6#$C4#$CD#$CE#$CF#$D6#$C9#$CE#$C1': '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$D2#$CF#$D3#$CC#$CF);
end.
