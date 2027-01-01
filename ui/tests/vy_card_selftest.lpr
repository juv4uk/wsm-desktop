{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест vy_card: правила картки пакета. Приймає добре, відхиляє погане, і щоразу каже чому.
  Реальна картка "Годинника" з ui/packages/hodynnyk перевіряється, якщо запуск іде з кореня репозиторію.

  Запуск: vy_card_selftest --selftest }

program vy_card_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, vy_card;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string); overload;
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure Check(const Name: string; Ok: Boolean); overload;
begin
  Check(Name, Ok, '');
end;

const
  Good =
    'card=1' + #10 +
    'id=hodynnyk' + #10 +
    'version=1.0' + #10 +
    'title=Годинник' + #10 +
    'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10;

function Parse(const T: string; var C: TCard): string;
var
  E: string;
begin
  if CardParse(T, C, E) then
    Parse := ''
  else
    Parse := E;
end;

function Rejects(const T: string): Boolean;
var
  C: TCard;
  E: string;
begin
  Rejects := (not CardParse(T, C, E)) and (E <> '');
end;

function ReadAll(const Path: string; var Text: string): Boolean;
var
  F: TFileStream;
begin
  ReadAll := FileExists(Path);
  Text := '';
  if not ReadAll then
    Exit;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  SetLength(Text, F.Size);
  if F.Size > 0 then
    F.ReadBuffer(Text[1], F.Size);
  F.Free;
end;

procedure TestMinimal;
var
  C: TCard;
  E: string;
  Base: string;
begin
  Base := 'card=1' + #10 + 'id=hello' + #10 + 'version=1.0' + #10 + 'title=Привіт' + #10 +
          'licence=LicenseRef-VOLNOSTI' + #10 + 'system=1' + #10 + 'icon=icon.txt' + #10;
  Check('мінімальна картка приймається', CardParse(Base, C, E), E);
  Check('мінімальна: поля на місці',
        (C.Id = 'hello') and (C.Version = '1.0') and (C.Title = 'Привіт') and (C.System = 1000) and
        (C.Icon = 'icon.txt') and (C.WinCount = 0) and (C.MenuCount = 0));
  Check('усі права без запису це none',
        (C.Rights[crScreen] = 'none') and (C.Rights[crKeyboard] = 'none') and (C.Rights[crClock] = 'none') and
        (C.Rights[crFiles] = 'none') and (C.Rights[crNet] = 'none'));
  Check('коментарі, порожні рядки й CRLF не заважають',
        CardParse('# початок' + #13#10 + #13#10 + StringReplace(Base, #10, #13#10, [rfReplaceAll]), C, E), E);
end;

procedure TestRequiredAndOrder;
var
  C: TCard;
  E: string;
begin
  Check('порожній текст відхиляється', Rejects(''));
  Check('перший ключ не card=1 відхиляється', Rejects('id=x' + #10 + 'card=1' + #10));
  Check('card=0 відхиляється', Rejects(StringReplace(Good, 'card=1', 'card=0', []) + 'icon=i' + #10));
  Check('card=3 відхиляється', Rejects(StringReplace(Good, 'card=1', 'card=3', []) + 'icon=i' + #10));
  Check('card=2 без нових ключів приймається',
        CardParse(StringReplace(Good, 'card=1', 'card=2', []) + 'icon=i' + #10, C, E) and
        (C.FormatVersion = 2) and (C.NeedCount = 0), E);
  Check('без icon відхиляється', Rejects(Good));
  Check('без id відхиляється',
        Rejects('card=1' + #10 + 'version=1' + #10 + 'title=T' + #10 + 'licence=L' + #10 + 'system=1' + #10 + 'icon=i' + #10));
  Check('рядок без = відхиляється', Rejects(Good + 'icon.txt' + #10));
  Check('повтор ключа відхиляється', Rejects(Good + 'icon=a' + #10 + 'icon=b' + #10));
  Check('невідомий ключ відхиляється (fail closed)', Rejects(Good + 'icon=i' + #10 + 'autostart=yes' + #10));
  Check('керівний символ у значенні відхиляється', Rejects(Good + 'icon=i' + #10 + 'run=a' + #1 + 'b' + #10));
  Parse(Good + 'icon=i' + #10, C);
end;

procedure TestDependencies;
var
  C: TCard;
  E, Base: string;
begin
  Base := StringReplace(Good, 'card=1', 'card=2', []) + 'icon=i' + #10;
  Check('card=2 приймає одну точну залежність',
        CardParse(Base + 'needs.1=hello-1.0-0123456' + #10, C, E) and
        (C.FormatVersion = 2) and (C.NeedCount = 1) and
        (C.Needs[0] = 'hello-1.0-0123456'), E);
  Check('card=2 приймає кілька послідовних залежностей',
        CardParse(Base + 'needs.1=hello-1.0-0123456' + #10 +
                  'needs.2=world-2.0-abcdef0' + #10, C, E) and
        (C.NeedCount = 2) and (C.Needs[1] = 'world-2.0-abcdef0'), E);
  Check('повтор того самого точного ID під іншим номером відхиляється',
        Rejects(Base + 'needs.1=hello-1.0-0123456' + #10 +
                'needs.2=hello-1.0-0123456' + #10));
  Check('card=1 не приймає needs',
        Rejects(Good + 'icon=i' + #10 + 'needs.1=hello-1.0-0123456' + #10));
  Check('ID залежності без 7 hex відхиляється',
        Rejects(Base + 'needs.1=hello-1.0-123456' + #10));
  Check('ID залежності без сегмента версії відхиляється',
        Rejects(Base + 'needs.1=hello-0123456' + #10));
  Check('ID залежності з порожнім сегментом версії відхиляється',
        Rejects(Base + 'needs.1=hello--0123456' + #10));
  Check('ID залежності з великими hex відхиляється',
        Rejects(Base + 'needs.1=hello-1.0-ABCDEF0' + #10));
  Check('ID залежності зі шляхом відхиляється',
        Rejects(Base + 'needs.1=../hello-1.0-0123456' + #10));
  Check('ID залежності максимальної довжини приймається',
        CardParse(Base + 'needs.1=' + StringOfChar('a', 63) + '-' +
                  StringOfChar('b', 31) + '-0123456' + #10, C, E) and
        (C.NeedCount = 1), E);
  Check('ID залежності понад максимальну довжину відхиляється',
        Rejects(Base + 'needs.1=a-' + StringOfChar('b', CardPackageIdMax - 9) +
                '-0123456' + #10));
  Check('дірка в нумерації залежностей відхиляється',
        Rejects(Base + 'needs.2=hello-1.0-0123456' + #10));
  Check('номер залежності з початковим нулем відхиляється',
        Rejects(Base + 'needs.01=hello-1.0-0123456' + #10));
  Check('залежність 33 відхиляється',
        Rejects(Base + 'needs.33=hello-1.0-0123456' + #10));
end;

procedure TestPackageIdGrammar;
begin
  Check('спільна граматика приймає точний ID', CardPackageIdValid('hello-1.0-0123456'));
  Check('спільна граматика відхиляє неповний хеш', not CardPackageIdValid('hello-1.0-123456'));
  Check('спільна граматика відхиляє відсутню версію', not CardPackageIdValid('hello-0123456'));
  Check('спільна граматика відхиляє ім''я довше 63 символів',
        not CardPackageIdValid(StringOfChar('a', 64) + '-1-0123456'));
  Check('спільна граматика відхиляє версію довше 31 символа',
        not CardPackageIdValid('hello-' + StringOfChar('b', 32) + '-0123456'));
  Check('спільна граматика відхиляє версію з крапки',
        not CardPackageIdValid('hello-.1-0123456'));
  Check('спільна граматика приймає дефіси в імені та версії',
        CardPackageIdValid('hello-world-1.0-beta-0123456'));
  Check('спільна граматика відхиляє великі літери в id',
        not CardPackageIdValid('Hello-1.0-0123456'));
  Check('спільна граматика приймає великі літери у version',
        CardPackageIdValid('hello-1.A-0123456'));
  Check('спільна граматика відхиляє шлях', not CardPackageIdValid('../hello-1.0-0123456'));
  Check('спільна граматика відхиляє великі hex', not CardPackageIdValid('hello-1.0-ABCDEF0'));
end;

procedure TestHardwareLevel;
var
  C: TCard;
  E, Base: string;
  Level: Byte;
begin
  Base := StringReplace(Good, 'card=1', 'card=2', []) + 'icon=i' + #10;
  Check('старий card=1 має сумісний клас v1',
        CardParse(Good + 'icon=i' + #10, C, E) and (C.HardwareLevel = 1), E);
  Check('card=2 без hw за замовчуванням має v1',
        CardParse(Base, C, E) and (C.HardwareLevel = 1), E);
  Check('card=2 приймає hw=v1',
        CardParse(Base + 'hw=v1' + #10, C, E) and (C.HardwareLevel = 1), E);
  Check('card=2 приймає hw=v2',
        CardParse(Base + 'hw=v2' + #10, C, E) and (C.HardwareLevel = 2), E);
  Check('card=2 приймає hw=v3',
        CardParse(Base + 'hw=v3' + #10, C, E) and (C.HardwareLevel = 3), E);
  Check('card=2 приймає hw=v4',
        CardParse(Base + 'hw=v4' + #10, C, E) and (C.HardwareLevel = 4), E);
  Check('card=1 не приймає hw', Rejects(Good + 'icon=i' + #10 + 'hw=v1' + #10));
  Check('hw=v0 відхиляється', Rejects(Base + 'hw=v0' + #10));
  Check('hw=v5 відхиляється', Rejects(Base + 'hw=v5' + #10));
  Check('hw без префікса v відхиляється', Rejects(Base + 'hw=3' + #10));
  Check('hw у верхньому регістрі відхиляється', Rejects(Base + 'hw=V3' + #10));
  Check('повтор hw відхиляється', Rejects(Base + 'hw=v1' + #10 + 'hw=v3' + #10));
  Check('назва класу v3 узгоджена з WsmCpuLevel',
        CardHardwareLevelParse('v3', Level) and (Level = 3) and
        (CardHardwareLevelName(Level) = 'x86-64-v3'));
  Check('невідомий числовий клас не видається за назву',
        CardHardwareLevelName(0) = 'невідомий');
end;

procedure TestNames;
var
  Base, E: string;
  C: TCard;
begin
  Base := 'card=1' + #10 + 'version=1' + #10 + 'title=T' + #10 + 'licence=L' + #10 + 'system=1' + #10 + 'icon=i' + #10;
  Check('id з великою літерою відхиляється', Rejects(Base + 'id=Hello' + #10));
  Check('id з крапки на початку відхиляється', Rejects(Base + 'id=.hidden' + #10));
  Check('id зі скісною рискою відхиляється', Rejects(Base + 'id=a/b' + #10));
  Check('id ".." відхиляється', Rejects(Base + 'id=..' + #10));
  Check('icon зі шляхом відхиляється', Rejects(StringReplace(Base, 'icon=i', 'icon=../x', []) + 'id=a' + #10));
  Check('run з диском відхиляється', Rejects(Base + 'id=a' + #10 + 'run=C:evil' + #10));
  Check('system не число відхиляється', Rejects(StringReplace(Base, 'system=1', 'system=abc', []) + 'id=a' + #10));
  Check('system з трьох частин відхиляється', Rejects(StringReplace(Base, 'system=1', 'system=1.2.3', []) + 'id=a' + #10));
  Check('system завеликий відхиляється', Rejects(StringReplace(Base, 'system=1', 'system=1000', []) + 'id=a' + #10));
  Check('system 0.1 приймається й дає 1',
        CardParse(StringReplace(Base, 'system=1', 'system=0.1', []) + 'id=a' + #10, C, E) and (C.System = 1), E);
  Check('system 2.15 дає 2015',
        CardParse(StringReplace(Base, 'system=1', 'system=2.15', []) + 'id=a' + #10, C, E) and (C.System = 2015), E);
end;


procedure TestHostileInput;
var
  C: TCard;
  E, T, Line: string;
  I: LongInt;
begin
  T := Good + 'icon=i';
  Check('останній рядок без LF приймається', CardParse(T, C, E), E);

  T := StringReplace(Good, 'title=Годинник',
    'title=' + StringOfChar('x', 65536), []) + 'icon=i' + #10;
  Check('рядок заголовка на 65536 байтів відхиляється', Rejects(T));

  T := 'card=1' + #10 + 'id=пакунок' + #10 + 'version=1' + #10 +
       'title=T' + #10 + 'licence=L' + #10 + 'system=1' + #10 + 'icon=i' + #10;
  Check('Unicode у машинному ID відхиляється', Rejects(T));

  T := 'card=1' + #10 + 'id=bad' + #0 + 'id' + #10 + 'version=1' + #10 +
       'title=T' + #10 + 'licence=L' + #10 + 'system=1' + #10 + 'icon=i' + #10;
  Check('NUL у машинному ID відхиляється', Rejects(T));

  T := StringReplace(Good, 'system=0.1',
    'system=' + StringOfChar('9', 1000), []) + 'icon=i' + #10;
  Check('число з 1000 цифр відхиляється до переповнення', Rejects(T));

  T := Good + 'icon=i' + #10 +
       'window.' + StringOfChar('9', 1000) + '.title=A' + #10;
  Check('індекс вікна з 1000 цифр відхиляється', Rejects(T));

  Line := 'rights.net=none' + #10;
  SetLength(T, Length(Line) * 100000);
  for I := 0 to 99999 do
    Move(Line[1], T[I * Length(Line) + 1], Length(Line));
  Check('100000 однакових ключів відхиляються', Rejects(Good + 'icon=i' + #10 + T));
end;

procedure TestWindows;
var
  C: TCard;
  E, Base: string;
begin
  Base := Good + 'icon=i' + #10;
  Check('вікно з розміром приймається',
        CardParse(Base + 'window.1.title=Вікно' + #10 + 'window.1.size=120x90' + #10 + 'window.1.resize=yes' + #10 +
                  'window.1.desk-icon=no' + #10, C, E), E);
  Check('вікно: розмір, resize і desk-icon прочитані',
        (C.WinCount = 1) and (C.Win[0].W = 120) and (C.Win[0].H = 90) and C.Win[0].Resize and (not C.Win[0].DeskIcon));
  Check('вікно без size відхиляється', Rejects(Base + 'window.1.title=A' + #10));
  Check('розмір не WxH відхиляється', Rejects(Base + 'window.1.title=A' + #10 + 'window.1.size=120' + #10));
  Check('розмір завеликий відхиляється', Rejects(Base + 'window.1.title=A' + #10 + 'window.1.size=5000x90' + #10));
  Check('розмір замалий відхиляється', Rejects(Base + 'window.1.title=A' + #10 + 'window.1.size=8x90' + #10));
  Check('нумерація вікон з діркою відхиляється',
        Rejects(Base + 'window.2.title=A' + #10 + 'window.2.size=100x100' + #10));
  Check('вікно 9 відхиляється',
        Rejects(Base + 'window.9.title=A' + #10 + 'window.9.size=100x100' + #10));
  Check('resize не yes/no відхиляється',
        Rejects(Base + 'window.1.title=A' + #10 + 'window.1.size=100x100' + #10 + 'window.1.resize=maybe' + #10));
end;

procedure TestMenus;
var
  C: TCard;
  E, Base: string;
begin
  Base := Good + 'icon=i' + #10;
  Check('меню з пунктами й роздільником приймається',
        CardParse(Base + 'menu.1.title=Файл' + #10 + 'menu.1.item.1=Відкрити|Ctrl+O|file.open' + #10 +
                  'menu.1.item.2=-' + #10 + 'menu.1.item.3=Закрити|Ctrl+W|window.close' + #10, C, E), E);
  Check('меню: пункти прочитані',
        (C.MenuCount = 1) and (C.Menu[0].Count = 3) and (C.Menu[0].Items[0].Text = 'Відкрити') and
        (C.Menu[0].Items[0].Hint = 'Ctrl+O') and (C.Menu[0].Items[0].Command = 'file.open') and
        C.Menu[0].Items[1].Separator and (C.Menu[0].Items[2].Command = 'window.close'));
  Check('пункт без команди відхиляється', Rejects(Base + 'menu.1.title=Ф' + #10 + 'menu.1.item.1=A|B' + #10));
  Check('пункт з порожнім текстом відхиляється',
        Rejects(Base + 'menu.1.title=Ф' + #10 + 'menu.1.item.1=|B|cmd' + #10));
  Check('команда з пробілом відхиляється',
        Rejects(Base + 'menu.1.title=Ф' + #10 + 'menu.1.item.1=A|B|do it' + #10));
  Check('пункти з дірою відхиляються',
        Rejects(Base + 'menu.1.title=Ф' + #10 + 'menu.1.item.2=A|B|cmd' + #10));
  Check('пункти без title меню відхиляються', Rejects(Base + 'menu.1.item.1=A|B|cmd' + #10));
  Check('пункт 17 відхиляється', Rejects(Base + 'menu.1.title=Ф' + #10 + 'menu.1.item.17=A|B|cmd' + #10));
end;

procedure TestRights;
var
  C: TCard;
  E, Base: string;
begin
  Base := Good + 'icon=i' + #10;
  Check('права з переліку приймаються',
        CardParse(Base + 'rights.screen=own-window' + #10 + 'rights.keyboard=when-focused' + #10 +
                  'rights.clock=read' + #10 + 'rights.files=ask' + #10 + 'rights.net=none' + #10, C, E), E);
  Check('права прочитані',
        (C.Rights[crScreen] = 'own-window') and (C.Rights[crKeyboard] = 'when-focused') and
        (C.Rights[crClock] = 'read') and (C.Rights[crFiles] = 'ask') and (C.Rights[crNet] = 'none'));
  Check('невідоме право відхиляється', Rejects(Base + 'rights.camera=yes' + #10));
  Check('недозволене значення права відхиляється', Rejects(Base + 'rights.net=full' + #10));
  Check('право без обмеження на мережу відхиляється', Rejects(Base + 'rights.net=any' + #10));
  Check('CardRightAllowed: none забороняє всі п’ять прав',
        CardRightAllowed(crScreen, 'none') and CardRightAllowed(crKeyboard, 'none') and
        CardRightAllowed(crClock, 'none') and CardRightAllowed(crFiles, 'none') and
        CardRightAllowed(crNet, 'none'));
  Check('CardRightAllowed знає перелік',
        CardRightAllowed(crFiles, 'own-folder') and (not CardRightAllowed(crClock, 'write')) and
        (CardRightName(crNet) = 'net'));
  Check('opens: розширення приймаються', CardParse(Base + 'opens=txt,md,nar' + #10, C, E), E);
  Check('opens: порожнє розширення відхиляється', Rejects(Base + 'opens=txt,,md' + #10));
  Check('opens: з крапкою відхиляється', Rejects(Base + 'opens=.txt' + #10));
end;

function Row(Ch: Char): string;
begin
  Row := StringOfChar(Ch, CardIconSize) + #10;
end;

procedure TestIcon;
var
  I: LongInt;
  Ic: TCardIcon;
  E, Full: string;
begin
  Full := '';
  for I := 1 to CardIconSize do
    Full := Full + Row('.');
  Check('значок 32x32 приймається', CardIconParse(Full, Ic, E), E);
  Check('значок: рядки прочитані', (Length(Ic[0]) = CardIconSize) and (Ic[31][1] = '.'));
  Check('значок з CRLF приймається', CardIconParse(StringReplace(Full, #10, #13#10, [rfReplaceAll]), Ic, E), E);
  Check('значок з 31 рядком відхиляється', not CardIconParse(Copy(Full, 1, Length(Full) - (CardIconSize + 1)), Ic, E));
  Check('значок з 33 рядками відхиляється', not CardIconParse(Full + Row('.'), Ic, E));
  Check('значок з довгим рядком відхиляється', not CardIconParse('.' + Full, Ic, E));
  Check('значок з чужим символом відхиляється',
        not CardIconParse(StringReplace(Full, '.', 'x', []), Ic, E));
  Check('порожній значок відхиляється', not CardIconParse('', Ic, E));
end;

procedure TestRealClock;
var
  T, E: string;
  C: TCard;
  Ic: TCardIcon;
  Dir: string;
begin
  Dir := 'ui' + PathDelim + 'packages' + PathDelim + 'hodynnyk' + PathDelim;
  if not ReadAll(Dir + 'package.card', T) then
  begin
    WriteLn('  SKIP  реальна картка "Годинника": запуск не з кореня репозиторію');
    Exit;
  end;
  Check('реальна картка "Годинника" проходить правила', CardParse(T, C, E), E);
  Check('реальна картка: id, вікно, меню, права',
        (C.Id = 'hodynnyk') and (C.WinCount = 1) and (C.MenuCount = 1) and (C.Menu[0].Count = 4) and
        (C.Rights[crClock] = 'read') and (C.Rights[crNet] = 'none') and (C.Rights[crFiles] = 'none'));
  Check('реальний значок "Годинника" має 32x32',
        ReadAll(Dir + C.Icon, T) and CardIconParse(T, Ic, E), E);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount < 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('vy_card_selftest --selftest');
    Halt(2);
  end;
  TestMinimal;
  TestRequiredAndOrder;
  TestDependencies;
  TestHardwareLevel;
  TestPackageIdGrammar;
  TestNames;
  TestHostileInput;
  TestWindows;
  TestMenus;
  TestRights;
  TestIcon;
  TestRealClock;
  WriteLn;
  WriteLn(Checks - Failures, ' з ', Checks, ' перевірок пройдено');
  if Failures > 0 then
    Halt(1);
end.
