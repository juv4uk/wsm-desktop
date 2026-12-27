{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ UTF8String як рядковий тип того самого ABI, що AnsiString.
  Перевіряємо байти UTF-8, а не лише прийняття назви:
  тип-аліас, приведення, const/var параметри, результат функції,
  конкатенацію, Length та індексацію байтів.
  Кісточка не виконує автоматичного перекодування між codepage:
  цей fixture має явний UTF-8 source code page і порівнює ті самі байти. }
program kernel_utf8string_alias;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

type
  TCaption = UTF8String;

var
  Caption: TCaption;
  CopyOfCaption: UTF8String;

function MakeCaption(const Prefix: UTF8String): UTF8String;
begin
  MakeCaption := Prefix + UTF8String(' — Вишня');
end;

procedure CopyCaption(const Source: UTF8String; var Dest: UTF8String);
begin
  Dest := Source;
end;

begin
  Caption := MakeCaption(UTF8String('Привіт'));
  CopyCaption(Caption, CopyOfCaption);

  if Length(Caption) <> 27 then
    Halt(1);
  if Caption <> UTF8String('Привіт — Вишня') then
    Halt(2);
  if Ord(Caption[1]) <> $D0 then
    Halt(3);
  if Ord(Caption[2]) <> $9F then
    Halt(4);
  if CopyOfCaption <> Caption then
    Halt(5);
  if Length(CopyOfCaption) <> 27 then
    Halt(6);

  WriteLn(Caption);
  WriteLn(Length(Caption));
  Halt(0);
end.
