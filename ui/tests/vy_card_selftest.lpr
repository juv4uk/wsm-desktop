{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_card: правила картки пакета. Прийма╓ добре, в╕дхиля╓ погане, ╕ щоразу каже чому.
  Реальна картка "Годинника" з ui/packages/hodynnyk перев╕ря╓ться, якщо запуск ╕де з кореня репозитор╕ю.

  Запуск: vy_card_selftest --selftest }

program vy_card_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, Classes, vy_card;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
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

const
  Good =
    'card=1' + #10 +
    'id=hodynnyk' + #10 +
    'version=1.0' + #10 +
    'title=Годинник' + #10 +
    'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10;

function Parse(const T: string; out C: TCard): string;
begin
  if CardParse(T, C, Result) then
    Result := '';
end;

function Rejects(const T: string): Boolean;
var
  C: TCard;
  E: string;
begin
  Result := (not CardParse(T, C, E)) and (E <> '');
end;

function ReadAll(const Path: string; out Text: string): Boolean;
var
  F: TFileStream;
begin
  Result := FileExists(Path);
  Text := '';
  if not Result then
    Exit;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Text, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Text[1], F.Size);
  finally
    F.Free;
  end;
end;

procedure TestMinimal;
var
  C: TCard;
  E: string;
  Base: string;
begin
  Base := 'card=1' + #10 + 'id=hello' + #10 + 'version=1.0' + #10 + 'title=Прив╕т' + #10 +
          'licence=LicenseRef-VOLNOSTI' + #10 + 'system=1' + #10 + 'icon=icon.txt' + #10;
  Check('м╕н╕мальна картка прийма╓ться', CardParse(Base, C, E), E);
  Check('м╕н╕мальна: поля на м╕сц╕',
        (C.Id = 'hello') and (C.Version = '1.0') and (C.Title = 'Прив╕т') and (C.System = 1000) and
        (C.Icon = 'icon.txt') and (C.WinCount = 0) and (C.MenuCount = 0));
  Check('ус╕ права без запису це none',
        (C.Rights[crScreen] = 'none') and (C.Rights[crKeyboard] = 'none') and (C.Rights[crClock] = 'none') and
        (C.Rights[crFiles] = 'none') and (C.Rights[crNet] = 'none'));
  Check('коментар╕, порожн╕ рядки й CRLF не заважають',
        CardParse('# початок' + #13#10 + #13#10 + StringReplace(Base, #10, #13#10, [rfReplaceAll]), C, E), E);
end;

procedure TestRequiredAndOrder;
var
  C: TCard;
  E: string;
begin
  Check('порожн╕й текст в╕дхиля╓ться', Rejects(''));
  Check('перший ключ не card=1 в╕дхиля╓ться', Rejects('id=x' + #10 + 'card=1' + #10));
  Check('card=0 в╕дхиля╓ться', Rejects(StringReplace(Good, 'card=1', 'card=0', []) + 'icon=i' + #10));
  Check('card=3 в╕дхиля╓ться', Rejects(StringReplace(Good, 'card=1', 'card=3', []) + 'icon=i' + #10));
  Check('card=2 без нових ключ╕в прийма╓ться',
        CardParse(StringReplace(Good, 'card=1', 'card=2', []) + 'icon=i' + #10, C, E) and
        (C.FormatVersion = 2) and (C.NeedCount = 0), E);
  Check('без icon в╕дхиля╓ться', Rejects(Good));
  Check('без id в╕дхиля╓ться',
        Rejects('card=1' + #10 + 'version=1' + #10 + 'title=T' + #10 + 'licence=L' + #10 + 'system=1' + #10 + 'icon=i' + #10));
  Check('рядок без = в╕дхиля╓ться', Rejects(Good + 'icon.txt' + #10));
  Check('повтор ключа в╕дхиля╓ться', Rejects(Good + 'icon=a' + #10 + 'icon=b' + #10));
  Check('нев╕домий ключ в╕дхиля╓ться (fail closed)', Rejects(Good + 'icon=i' + #10 + 'autostart=yes' + #10));
  Check('кер╕вний символ у значенн╕ в╕дхиля╓ться', Rejects(Good + 'icon=i' + #10 + 'run=a' + #1 + 'b' + #10));
  Parse(Good + 'icon=i' + #10, C);
end;

procedure TestDependencies;
var
  C: TCard;
  E, Base: string;
begin
  Base := StringReplace(Good, 'card=1', 'card=2', []) + 'icon=i' + #10;
  Check('card=2 прийма╓ одну точну залежн╕сть',
        CardParse(Base + 'needs.1=hello-1.0-0123456' + #10, C, E) and
        (C.FormatVersion = 2) and (C.NeedCount = 1) and
        (C.Needs[0] = 'hello-1.0-0123456'), E);
  Check('card=2 прийма╓ к╕лька посл╕довних залежностей',
        CardParse(Base + 'needs.1=hello-1.0-0123456' + #10 +
                  'needs.2=world-2.0-abcdef0' + #10, C, E) and
        (C.NeedCount = 2) and (C.Needs[1] = 'world-2.0-abcdef0'), E);
  Check('повтор того самого точного ID п╕д ╕ншим номером в╕дхиля╓ться',
        Rejects(Base + 'needs.1=hello-1.0-0123456' + #10 +
                'needs.2=hello-1.0-0123456' + #10));
  Check('card=1 не прийма╓ needs',
        Rejects(Good + 'icon=i' + #10 + 'needs.1=hello-1.0-0123456' + #10));
  Check('ID залежност╕ без 7 hex в╕дхиля╓ться',
        Rejects(Base + 'needs.1=hello-1.0-123456' + #10));
  Check('ID залежност╕ без сегмента верс╕╖ в╕дхиля╓ться',
        Rejects(Base + 'needs.1=hello-0123456' + #10));
  Check('ID залежност╕ з порожн╕м сегментом верс╕╖ в╕дхиля╓ться',
        Rejects(Base + 'needs.1=hello--0123456' + #10));
  Check('ID залежност╕ з великими hex в╕дхиля╓ться',
        Rejects(Base + 'needs.1=hello-1.0-ABCDEF0' + #10));
  Check('ID залежност╕ з╕ шляхом в╕дхиля╓ться',
        Rejects(Base + 'needs.1=../hello-1.0-0123456' + #10));
  Check('ID залежност╕ максимально╖ довжини прийма╓ться',
        CardParse(Base + 'needs.1=' + StringOfChar('a', 63) + '-' +
                  StringOfChar('b', 31) + '-0123456' + #10, C, E) and
        (C.NeedCount = 1), E);
  Check('ID залежност╕ понад максимальну довжину в╕дхиля╓ться',
        Rejects(Base + 'needs.1=a-' + StringOfChar('b', CardPackageIdMax - 9) +
                '-0123456' + #10));
  Check('д╕рка в нумерац╕╖ залежностей в╕дхиля╓ться',
        Rejects(Base + 'needs.2=hello-1.0-0123456' + #10));
  Check('номер залежност╕ з початковим нулем в╕дхиля╓ться',
        Rejects(Base + 'needs.01=hello-1.0-0123456' + #10));
  Check('залежн╕сть 33 в╕дхиля╓ться',
        Rejects(Base + 'needs.33=hello-1.0-0123456' + #10));
end;

procedure TestPackageIdGrammar;
begin
  Check('сп╕льна граматика прийма╓ точний ID', CardPackageIdValid('hello-1.0-0123456'));
  Check('сп╕льна граматика в╕дхиля╓ неповний хеш', not CardPackageIdValid('hello-1.0-123456'));
  Check('сп╕льна граматика в╕дхиля╓ в╕дсутню верс╕ю', not CardPackageIdValid('hello-0123456'));
  Check('сп╕льна граматика в╕дхиля╓ ╕м''я довше 63 символ╕в',
        not CardPackageIdValid(StringOfChar('a', 64) + '-1-0123456'));
  Check('сп╕льна граматика в╕дхиля╓ верс╕ю довше 31 символа',
        not CardPackageIdValid('hello-' + StringOfChar('b', 32) + '-0123456'));
  Check('сп╕льна граматика в╕дхиля╓ верс╕ю з крапки',
        not CardPackageIdValid('hello-.1-0123456'));
  Check('сп╕льна граматика прийма╓ деф╕си в ╕мен╕ та верс╕╖',
        CardPackageIdValid('hello-world-1.0-beta-0123456'));
  Check('сп╕льна граматика в╕дхиля╓ велик╕ л╕тери в id',
        not CardPackageIdValid('Hello-1.0-0123456'));
  Check('сп╕льна граматика прийма╓ велик╕ л╕тери у version',
        CardPackageIdValid('hello-1.A-0123456'));
  Check('сп╕льна граматика в╕дхиля╓ шлях', not CardPackageIdValid('../hello-1.0-0123456'));
  Check('сп╕льна граматика в╕дхиля╓ велик╕ hex', not CardPackageIdValid('hello-1.0-ABCDEF0'));
end;

procedure TestHardwareLevel;
var
  C: TCard;
  E, Base: string;
  Level: Byte;
begin
  Base := StringReplace(Good, 'card=1', 'card=2', []) + 'icon=i' + #10;
  Check('старий card=1 ма╓ сум╕сний клас v1',
        CardParse(Good + 'icon=i' + #10, C, E) and (C.HardwareLevel = 1), E);
  Check('card=2 без hw за замовчуванням ма╓ v1',
        CardParse(Base, C, E) and (C.HardwareLevel = 1), E);
  Check('card=2 прийма╓ hw=v1',
        CardParse(Base + 'hw=v1' + #10, C, E) and (C.HardwareLevel = 1), E);
  Check('card=2 прийма╓ hw=v2',
        CardParse(Base + 'hw=v2' + #10, C, E) and (C.HardwareLevel = 2), E);
  Check('card=2 прийма╓ hw=v3',
        CardParse(Base + 'hw=v3' + #10, C, E) and (C.HardwareLevel = 3), E);
  Check('card=2 прийма╓ hw=v4',
        CardParse(Base + 'hw=v4' + #10, C, E) and (C.HardwareLevel = 4), E);
  Check('card=1 не прийма╓ hw', Rejects(Good + 'icon=i' + #10 + 'hw=v1' + #10));
  Check('hw=v0 в╕дхиля╓ться', Rejects(Base + 'hw=v0' + #10));
  Check('hw=v5 в╕дхиля╓ться', Rejects(Base + 'hw=v5' + #10));
  Check('hw без преф╕кса v в╕дхиля╓ться', Rejects(Base + 'hw=3' + #10));
  Check('hw у верхньому рег╕стр╕ в╕дхиля╓ться', Rejects(Base + 'hw=V3' + #10));
  Check('повтор hw в╕дхиля╓ться', Rejects(Base + 'hw=v1' + #10 + 'hw=v3' + #10));
  Check('назва класу v3 узгоджена з WsmCpuLevel',
        CardHardwareLevelParse('v3', Level) and (Level = 3) and
        (CardHardwareLevelName(Level) = 'x86-64-v3'));
  Check('нев╕домий числовий клас не вида╓ться за назву',
        CardHardwareLevelName(0) = 'нев╕домий');
end;

procedure TestNames;
var
  Base, E: string;
  C: TCard;
begin
  Base := 'card=1' + #10 + 'version=1' + #10 + 'title=T' + #10 + 'licence=L' + #10 + 'system=1' + #10 + 'icon=i' + #10;
  Check('id з великою л╕терою в╕дхиля╓ться', Rejects(Base + 'id=Hello' + #10));
  Check('id з крапки на початку в╕дхиля╓ться', Rejects(Base + 'id=.hidden' + #10));
  Check('id з╕ ск╕сною рискою в╕дхиля╓ться', Rejects(Base + 'id=a/b' + #10));
  Check('id ".." в╕дхиля╓ться', Rejects(Base + 'id=..' + #10));
  Check('icon з╕ шляхом в╕дхиля╓ться', Rejects(StringReplace(Base, 'icon=i', 'icon=../x', []) + 'id=a' + #10));
  Check('run з диском в╕дхиля╓ться', Rejects(Base + 'id=a' + #10 + 'run=C:evil' + #10));
  Check('system не число в╕дхиля╓ться', Rejects(StringReplace(Base, 'system=1', 'system=abc', []) + 'id=a' + #10));
  Check('system з трьох частин в╕дхиля╓ться', Rejects(StringReplace(Base, 'system=1', 'system=1.2.3', []) + 'id=a' + #10));
  Check('system завеликий в╕дхиля╓ться', Rejects(StringReplace(Base, 'system=1', 'system=1000', []) + 'id=a' + #10));
  Check('system 0.1 прийма╓ться й да╓ 1',
        CardParse(StringReplace(Base, 'system=1', 'system=0.1', []) + 'id=a' + #10, C, E) and (C.System = 1), E);
  Check('system 2.15 да╓ 2015',
        CardParse(StringReplace(Base, 'system=1', 'system=2.15', []) + 'id=a' + #10, C, E) and (C.System = 2015), E);
end;


procedure TestHostileInput;
var
  C: TCard;
  E, T, Line: string;
  I: LongInt;
begin
  T := Good + 'icon=i';
  Check('останн╕й рядок без LF прийма╓ться', CardParse(T, C, E), E);

  T := StringReplace(Good, 'title=Годинник',
    'title=' + StringOfChar('x', 65536), []) + 'icon=i' + #10;
  Check('рядок заголовка на 65536 байт╕в в╕дхиля╓ться', Rejects(T));

  T := 'card=1' + #10 + 'id=пакунок' + #10 + 'version=1' + #10 +
       'title=T' + #10 + 'licence=L' + #10 + 'system=1' + #10 + 'icon=i' + #10;
  Check('Unicode у машинному ID в╕дхиля╓ться', Rejects(T));

  T := 'card=1' + #10 + 'id=bad' + #0 + 'id' + #10 + 'version=1' + #10 +
       'title=T' + #10 + 'licence=L' + #10 + 'system=1' + #10 + 'icon=i' + #10;
  Check('NUL у машинному ID в╕дхиля╓ться', Rejects(T));

  T := StringReplace(Good, 'system=0.1',
    'system=' + StringOfChar('9', 1000), []) + 'icon=i' + #10;
  Check('число з 1000 цифр в╕дхиля╓ться до переповнення', Rejects(T));

  T := Good + 'icon=i' + #10 +
       'window.' + StringOfChar('9', 1000) + '.title=A' + #10;
  Check('╕ндекс в╕кна з 1000 цифр в╕дхиля╓ться', Rejects(T));

  Line := 'rights.net=none' + #10;
  SetLength(T, Length(Line) * 100000);
  for I := 0 to 99999 do
    Move(Line[1], T[I * Length(Line) + 1], Length(Line));
  Check('100000 однакових ключ╕в в╕дхиляються', Rejects(Good + 'icon=i' + #10 + T));
end;

procedure TestWindows;
var
  C: TCard;
  E, Base: string;
begin
  Base := Good + 'icon=i' + #10;
  Check('в╕кно з розм╕ром прийма╓ться',
        CardParse(Base + 'window.1.title=В╕кно' + #10 + 'window.1.size=120x90' + #10 + 'window.1.resize=yes' + #10 +
                  'window.1.desk-icon=no' + #10, C, E), E);
  Check('в╕кно: розм╕р, resize ╕ desk-icon прочитан╕',
        (C.WinCount = 1) and (C.Win[0].W = 120) and (C.Win[0].H = 90) and C.Win[0].Resize and (not C.Win[0].DeskIcon));
  Check('в╕кно без size в╕дхиля╓ться', Rejects(Base + 'window.1.title=A' + #10));
  Check('розм╕р не WxH в╕дхиля╓ться', Rejects(Base + 'window.1.title=A' + #10 + 'window.1.size=120' + #10));
  Check('розм╕р завеликий в╕дхиля╓ться', Rejects(Base + 'window.1.title=A' + #10 + 'window.1.size=5000x90' + #10));
  Check('розм╕р замалий в╕дхиля╓ться', Rejects(Base + 'window.1.title=A' + #10 + 'window.1.size=8x90' + #10));
  Check('нумерац╕я в╕кон з д╕ркою в╕дхиля╓ться',
        Rejects(Base + 'window.2.title=A' + #10 + 'window.2.size=100x100' + #10));
  Check('в╕кно 9 в╕дхиля╓ться',
        Rejects(Base + 'window.9.title=A' + #10 + 'window.9.size=100x100' + #10));
  Check('resize не yes/no в╕дхиля╓ться',
        Rejects(Base + 'window.1.title=A' + #10 + 'window.1.size=100x100' + #10 + 'window.1.resize=maybe' + #10));
end;

procedure TestMenus;
var
  C: TCard;
  E, Base: string;
begin
  Base := Good + 'icon=i' + #10;
  Check('меню з пунктами й розд╕льником прийма╓ться',
        CardParse(Base + 'menu.1.title=Файл' + #10 + 'menu.1.item.1=В╕дкрити|Ctrl+O|file.open' + #10 +
                  'menu.1.item.2=-' + #10 + 'menu.1.item.3=Закрити|Ctrl+W|window.close' + #10, C, E), E);
  Check('меню: пункти прочитан╕',
        (C.MenuCount = 1) and (C.Menu[0].Count = 3) and (C.Menu[0].Items[0].Text = 'В╕дкрити') and
        (C.Menu[0].Items[0].Hint = 'Ctrl+O') and (C.Menu[0].Items[0].Command = 'file.open') and
        C.Menu[0].Items[1].Separator and (C.Menu[0].Items[2].Command = 'window.close'));
  Check('пункт без команди в╕дхиля╓ться', Rejects(Base + 'menu.1.title=Ф' + #10 + 'menu.1.item.1=A|B' + #10));
  Check('пункт з порожн╕м текстом в╕дхиля╓ться',
        Rejects(Base + 'menu.1.title=Ф' + #10 + 'menu.1.item.1=|B|cmd' + #10));
  Check('команда з проб╕лом в╕дхиля╓ться',
        Rejects(Base + 'menu.1.title=Ф' + #10 + 'menu.1.item.1=A|B|do it' + #10));
  Check('пункти з д╕рою в╕дхиляються',
        Rejects(Base + 'menu.1.title=Ф' + #10 + 'menu.1.item.2=A|B|cmd' + #10));
  Check('пункти без title меню в╕дхиляються', Rejects(Base + 'menu.1.item.1=A|B|cmd' + #10));
  Check('пункт 17 в╕дхиля╓ться', Rejects(Base + 'menu.1.title=Ф' + #10 + 'menu.1.item.17=A|B|cmd' + #10));
end;

procedure TestRights;
var
  C: TCard;
  E, Base: string;
begin
  Base := Good + 'icon=i' + #10;
  Check('права з перел╕ку приймаються',
        CardParse(Base + 'rights.screen=own-window' + #10 + 'rights.keyboard=when-focused' + #10 +
                  'rights.clock=read' + #10 + 'rights.files=ask' + #10 + 'rights.net=none' + #10, C, E), E);
  Check('права прочитан╕',
        (C.Rights[crScreen] = 'own-window') and (C.Rights[crKeyboard] = 'when-focused') and
        (C.Rights[crClock] = 'read') and (C.Rights[crFiles] = 'ask') and (C.Rights[crNet] = 'none'));
  Check('нев╕доме право в╕дхиля╓ться', Rejects(Base + 'rights.camera=yes' + #10));
  Check('недозволене значення права в╕дхиля╓ться', Rejects(Base + 'rights.net=full' + #10));
  Check('право без обмеження на мережу в╕дхиля╓ться', Rejects(Base + 'rights.net=any' + #10));
  Check('CardRightAllowed зна╓ перел╕к',
        CardRightAllowed(crFiles, 'own-folder') and (not CardRightAllowed(crClock, 'write')) and
        (CardRightName(crNet) = 'net'));
  Check('opens: розширення приймаються', CardParse(Base + 'opens=txt,md,nar' + #10, C, E), E);
  Check('opens: порожн╓ розширення в╕дхиля╓ться', Rejects(Base + 'opens=txt,,md' + #10));
  Check('opens: з крапкою в╕дхиля╓ться', Rejects(Base + 'opens=.txt' + #10));
end;

function Row(Ch: Char): string;
begin
  Result := StringOfChar(Ch, CardIconSize) + #10;
end;

procedure TestIcon;
var
  I: Integer;
  Ic: TCardIcon;
  E, Full: string;
begin
  Full := '';
  for I := 1 to CardIconSize do
    Full := Full + Row('.');
  Check('значок 32x32 прийма╓ться', CardIconParse(Full, Ic, E), E);
  Check('значок: рядки прочитан╕', (Length(Ic[0]) = CardIconSize) and (Ic[31][1] = '.'));
  Check('значок з CRLF прийма╓ться', CardIconParse(StringReplace(Full, #10, #13#10, [rfReplaceAll]), Ic, E), E);
  Check('значок з 31 рядком в╕дхиля╓ться', not CardIconParse(Copy(Full, 1, Length(Full) - (CardIconSize + 1)), Ic, E));
  Check('значок з 33 рядками в╕дхиля╓ться', not CardIconParse(Full + Row('.'), Ic, E));
  Check('значок з довгим рядком в╕дхиля╓ться', not CardIconParse('.' + Full, Ic, E));
  Check('значок з чужим символом в╕дхиля╓ться',
        not CardIconParse(StringReplace(Full, '.', 'x', []), Ic, E));
  Check('порожн╕й значок в╕дхиля╓ться', not CardIconParse('', Ic, E));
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
    WriteLn('  SKIP  реальна картка "Годинника": запуск не з кореня репозитор╕ю');
    Exit;
  end;
  Check('реальна картка "Годинника" проходить правила', CardParse(T, C, E), E);
  Check('реальна картка: id, в╕кно, меню, права',
        (C.Id = 'hodynnyk') and (C.WinCount = 1) and (C.MenuCount = 1) and (C.Menu[0].Count = 4) and
        (C.Rights[crClock] = 'read') and (C.Rights[crNet] = 'none') and (C.Rights[crFiles] = 'none'));
  Check('реальний значок "Годинника" ма╓ 32x32',
        ReadAll(Dir + C.Icon, T) and CardIconParse(T, Ic, E), E);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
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
  WriteLn(Checks - Failures, ' з ', Checks, ' перев╕рок пройдено');
  if Failures > 0 then
    Halt(1);
end.
