{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_card: правила картки пакета. Прийма╓ добре, в╕дхиля╓ погане, ╕ щоразу каже чому.
  Реальна картка "Годинника" з ui/packages/hodynnyk перев╕ря╓ться, якщо запуск ╕де з кореня репозитор╕ю.

  Запуск: vy_card_selftest --selftest }

program vy_card_selftest;

{$mode objfpc}{$H+}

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
    'title='#$E7#$CF#$C4#$C9#$CE#$CE#$C9#$CB'' + #10 +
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
  Base := 'card=1' + #10 + 'id=hello' + #10 + 'version=1.0' + #10 + 'title='#$F0#$D2#$C9#$D7#$A6#$D4'' + #10 +
          'licence=LicenseRef-VOLNOSTI' + #10 + 'system=1' + #10 + 'icon=icon.txt' + #10;
  Check(#$CD#$A6#$CE#$A6#$CD#$C1#$CC#$D8#$CE#$C1' '#$CB#$C1#$D2#$D4#$CB#$C1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', CardParse(Base, C, E), E);
  Check(#$CD#$A6#$CE#$A6#$CD#$C1#$CC#$D8#$CE#$C1': '#$D0#$CF#$CC#$D1' '#$CE#$C1' '#$CD#$A6#$D3#$C3#$A6'',
        (C.Id = 'hello') and (C.Version = '1.0') and (C.Title = #$F0#$D2#$C9#$D7#$A6#$D4'') and (C.System = 1000) and
        (C.Icon = 'icon.txt') and (C.WinCount = 0) and (C.MenuCount = 0));
  Check(#$D5#$D3#$A6' '#$D0#$D2#$C1#$D7#$C1' '#$C2#$C5#$DA' '#$DA#$C1#$D0#$C9#$D3#$D5' '#$C3#$C5' none',
        (C.Rights[crScreen] = 'none') and (C.Rights[crKeyboard] = 'none') and (C.Rights[crClock] = 'none') and
        (C.Rights[crFiles] = 'none') and (C.Rights[crNet] = 'none'));
  Check(#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2#$A6', '#$D0#$CF#$D2#$CF#$D6#$CE#$A6' '#$D2#$D1#$C4#$CB#$C9' '#$CA' CRLF '#$CE#$C5' '#$DA#$C1#$D7#$C1#$D6#$C1#$C0#$D4#$D8'',
        CardParse('# '#$D0#$CF#$DE#$C1#$D4#$CF#$CB'' + #13#10 + #13#10 + StringReplace(Base, #10, #13#10, [rfReplaceAll]), C, E), E);
end;

procedure TestRequiredAndOrder;
var
  C: TCard;
  E: string;
begin
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D4#$C5#$CB#$D3#$D4' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(''));
  Check(#$D0#$C5#$D2#$DB#$C9#$CA' '#$CB#$CC#$C0#$DE' '#$CE#$C5' card=1 '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects('id=x' + #10 + 'card=1' + #10));
  Check('card=0 '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(StringReplace(Good, 'card=1', 'card=0', []) + 'icon=i' + #10));
  Check('card=3 '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(StringReplace(Good, 'card=1', 'card=3', []) + 'icon=i' + #10));
  Check('card=2 '#$C2#$C5#$DA' '#$CE#$CF#$D7#$C9#$C8' '#$CB#$CC#$C0#$DE#$A6#$D7' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'',
        CardParse(StringReplace(Good, 'card=1', 'card=2', []) + 'icon=i' + #10, C, E) and
        (C.FormatVersion = 2) and (C.NeedCount = 0), E);
  Check(#$C2#$C5#$DA' icon '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Good));
  Check(#$C2#$C5#$DA' id '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects('card=1' + #10 + 'version=1' + #10 + 'title=T' + #10 + 'licence=L' + #10 + 'system=1' + #10 + 'icon=i' + #10));
  Check(#$D2#$D1#$C4#$CF#$CB' '#$C2#$C5#$DA' = '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Good + 'icon.txt' + #10));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2' '#$CB#$CC#$C0#$DE#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Good + 'icon=a' + #10 + 'icon=b' + #10));
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CB#$CC#$C0#$DE' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' (fail closed)', Rejects(Good + 'icon=i' + #10 + 'autostart=yes' + #10));
  Check(#$CB#$C5#$D2#$A6#$D7#$CE#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$D5' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Good + 'icon=i' + #10 + 'run=a' + #1 + 'b' + #10));
  Parse(Good + 'icon=i' + #10, C);
end;

procedure TestDependencies;
var
  C: TCard;
  E, Base: string;
begin
  Base := StringReplace(Good, 'card=1', 'card=2', []) + 'icon=i' + #10;
  Check('card=2 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$CF#$C4#$CE#$D5' '#$D4#$CF#$DE#$CE#$D5' '#$DA#$C1#$CC#$C5#$D6#$CE#$A6#$D3#$D4#$D8'',
        CardParse(Base + 'needs.1=hello-1.0-0123456' + #10, C, E) and
        (C.FormatVersion = 2) and (C.NeedCount = 1) and
        (C.Needs[0] = 'hello-1.0-0123456'), E);
  Check('card=2 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$CB#$A6#$CC#$D8#$CB#$C1' '#$D0#$CF#$D3#$CC#$A6#$C4#$CF#$D7#$CE#$C9#$C8' '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$C5#$CA'',
        CardParse(Base + 'needs.1=hello-1.0-0123456' + #10 +
                  'needs.2=world-2.0-abcdef0' + #10, C, E) and
        (C.NeedCount = 2) and (C.Needs[1] = 'world-2.0-abcdef0'), E);
  Check(#$D0#$CF#$D7#$D4#$CF#$D2' '#$D4#$CF#$C7#$CF' '#$D3#$C1#$CD#$CF#$C7#$CF' '#$D4#$CF#$DE#$CE#$CF#$C7#$CF' ID '#$D0#$A6#$C4' '#$A6#$CE#$DB#$C9#$CD' '#$CE#$CF#$CD#$C5#$D2#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'needs.1=hello-1.0-0123456' + #10 +
                'needs.2=hello-1.0-0123456' + #10));
  Check('card=1 '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' needs',
        Rejects(Good + 'icon=i' + #10 + 'needs.1=hello-1.0-0123456' + #10));
  Check('ID '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$A6' '#$C2#$C5#$DA' 7 hex '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'needs.1=hello-1.0-123456' + #10));
  Check('ID '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$A6' '#$C2#$C5#$DA' '#$D3#$C5#$C7#$CD#$C5#$CE#$D4#$C1' '#$D7#$C5#$D2#$D3#$A6#$A7' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'needs.1=hello-0123456' + #10));
  Check('ID '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$A6' '#$DA' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CD' '#$D3#$C5#$C7#$CD#$C5#$CE#$D4#$CF#$CD' '#$D7#$C5#$D2#$D3#$A6#$A7' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'needs.1=hello--0123456' + #10));
  Check('ID '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$A6' '#$DA' '#$D7#$C5#$CC#$C9#$CB#$C9#$CD#$C9' hex '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'needs.1=hello-1.0-ABCDEF0' + #10));
  Check('ID '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$A6' '#$DA#$A6' '#$DB#$CC#$D1#$C8#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'needs.1=../hello-1.0-0123456' + #10));
  Check('ID '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$A6' '#$CD#$C1#$CB#$D3#$C9#$CD#$C1#$CC#$D8#$CE#$CF#$A7' '#$C4#$CF#$D7#$D6#$C9#$CE#$C9' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'',
        CardParse(Base + 'needs.1=' + StringOfChar('a', 63) + '-' +
                  StringOfChar('b', 31) + '-0123456' + #10, C, E) and
        (C.NeedCount = 1), E);
  Check('ID '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$A6' '#$D0#$CF#$CE#$C1#$C4' '#$CD#$C1#$CB#$D3#$C9#$CD#$C1#$CC#$D8#$CE#$D5' '#$C4#$CF#$D7#$D6#$C9#$CE#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'needs.1=a-' + StringOfChar('b', CardPackageIdMax - 9) +
                '-0123456' + #10));
  Check(#$C4#$A6#$D2#$CB#$C1' '#$D7' '#$CE#$D5#$CD#$C5#$D2#$C1#$C3#$A6#$A7' '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$C5#$CA' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'needs.2=hello-1.0-0123456' + #10));
  Check(#$CE#$CF#$CD#$C5#$D2' '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$A6' '#$DA' '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$C9#$CD' '#$CE#$D5#$CC#$C5#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'needs.01=hello-1.0-0123456' + #10));
  Check(#$DA#$C1#$CC#$C5#$D6#$CE#$A6#$D3#$D4#$D8' 33 '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'needs.33=hello-1.0-0123456' + #10));
end;

procedure TestPackageIdGrammar;
begin
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C1' '#$C7#$D2#$C1#$CD#$C1#$D4#$C9#$CB#$C1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$D4#$CF#$DE#$CE#$C9#$CA' ID', CardPackageIdValid('hello-1.0-0123456'));
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C1' '#$C7#$D2#$C1#$CD#$C1#$D4#$C9#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$CE#$C5#$D0#$CF#$D7#$CE#$C9#$CA' '#$C8#$C5#$DB'', not CardPackageIdValid('hello-1.0-123456'));
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C1' '#$C7#$D2#$C1#$CD#$C1#$D4#$C9#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$C0' '#$D7#$C5#$D2#$D3#$A6#$C0'', not CardPackageIdValid('hello-0123456'));
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C1' '#$C7#$D2#$C1#$CD#$C1#$D4#$C9#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$A6#$CD''''#$D1' '#$C4#$CF#$D7#$DB#$C5' 63 '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7'',
        not CardPackageIdValid(StringOfChar('a', 64) + '-1-0123456'));
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C1' '#$C7#$D2#$C1#$CD#$C1#$D4#$C9#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D7#$C5#$D2#$D3#$A6#$C0' '#$C4#$CF#$D7#$DB#$C5' 31 '#$D3#$C9#$CD#$D7#$CF#$CC#$C1'',
        not CardPackageIdValid('hello-' + StringOfChar('b', 32) + '-0123456'));
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C1' '#$C7#$D2#$C1#$CD#$C1#$D4#$C9#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D7#$C5#$D2#$D3#$A6#$C0' '#$DA' '#$CB#$D2#$C1#$D0#$CB#$C9'',
        not CardPackageIdValid('hello-.1-0123456'));
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C1' '#$C7#$D2#$C1#$CD#$C1#$D4#$C9#$CB#$C1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$C4#$C5#$C6#$A6#$D3#$C9' '#$D7' '#$A6#$CD#$C5#$CE#$A6' '#$D4#$C1' '#$D7#$C5#$D2#$D3#$A6#$A7'',
        CardPackageIdValid('hello-world-1.0-beta-0123456'));
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C1' '#$C7#$D2#$C1#$CD#$C1#$D4#$C9#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D7#$C5#$CC#$C9#$CB#$A6' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$D7' id',
        not CardPackageIdValid('Hello-1.0-0123456'));
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C1' '#$C7#$D2#$C1#$CD#$C1#$D4#$C9#$CB#$C1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$D7#$C5#$CC#$C9#$CB#$A6' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$D5' version',
        CardPackageIdValid('hello-1.A-0123456'));
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C1' '#$C7#$D2#$C1#$CD#$C1#$D4#$C9#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$DB#$CC#$D1#$C8'', not CardPackageIdValid('../hello-1.0-0123456'));
  Check(#$D3#$D0#$A6#$CC#$D8#$CE#$C1' '#$C7#$D2#$C1#$CD#$C1#$D4#$C9#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D7#$C5#$CC#$C9#$CB#$A6' hex', not CardPackageIdValid('hello-1.0-ABCDEF0'));
end;

procedure TestHardwareLevel;
var
  C: TCard;
  E, Base: string;
  Level: Byte;
begin
  Base := StringReplace(Good, 'card=1', 'card=2', []) + 'icon=i' + #10;
  Check(#$D3#$D4#$C1#$D2#$C9#$CA' card=1 '#$CD#$C1#$A4' '#$D3#$D5#$CD#$A6#$D3#$CE#$C9#$CA' '#$CB#$CC#$C1#$D3' v1',
        CardParse(Good + 'icon=i' + #10, C, E) and (C.HardwareLevel = 1), E);
  Check('card=2 '#$C2#$C5#$DA' hw '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD' '#$CD#$C1#$A4' v1',
        CardParse(Base, C, E) and (C.HardwareLevel = 1), E);
  Check('card=2 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' hw=v1',
        CardParse(Base + 'hw=v1' + #10, C, E) and (C.HardwareLevel = 1), E);
  Check('card=2 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' hw=v2',
        CardParse(Base + 'hw=v2' + #10, C, E) and (C.HardwareLevel = 2), E);
  Check('card=2 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' hw=v3',
        CardParse(Base + 'hw=v3' + #10, C, E) and (C.HardwareLevel = 3), E);
  Check('card=2 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' hw=v4',
        CardParse(Base + 'hw=v4' + #10, C, E) and (C.HardwareLevel = 4), E);
  Check('card=1 '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' hw', Rejects(Good + 'icon=i' + #10 + 'hw=v1' + #10));
  Check('hw=v0 '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'hw=v0' + #10));
  Check('hw=v5 '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'hw=v5' + #10));
  Check('hw '#$C2#$C5#$DA' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3#$C1' v '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'hw=3' + #10));
  Check('hw '#$D5' '#$D7#$C5#$D2#$C8#$CE#$D8#$CF#$CD#$D5' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'hw=V3' + #10));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2' hw '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'hw=v1' + #10 + 'hw=v3' + #10));
  Check(#$CE#$C1#$DA#$D7#$C1' '#$CB#$CC#$C1#$D3#$D5' v3 '#$D5#$DA#$C7#$CF#$C4#$D6#$C5#$CE#$C1' '#$DA' WsmCpuLevel',
        CardHardwareLevelParse('v3', Level) and (Level = 3) and
        (CardHardwareLevelName(Level) = 'x86-64-v3'));
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$DE#$C9#$D3#$CC#$CF#$D7#$C9#$CA' '#$CB#$CC#$C1#$D3' '#$CE#$C5' '#$D7#$C9#$C4#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA#$C1' '#$CE#$C1#$DA#$D7#$D5'',
        CardHardwareLevelName(0) = #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA'');
end;

procedure TestNames;
var
  Base, E: string;
  C: TCard;
begin
  Base := 'card=1' + #10 + 'version=1' + #10 + 'title=T' + #10 + 'licence=L' + #10 + 'system=1' + #10 + 'icon=i' + #10;
  Check('id '#$DA' '#$D7#$C5#$CC#$C9#$CB#$CF#$C0' '#$CC#$A6#$D4#$C5#$D2#$CF#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'id=Hello' + #10));
  Check('id '#$DA' '#$CB#$D2#$C1#$D0#$CB#$C9' '#$CE#$C1' '#$D0#$CF#$DE#$C1#$D4#$CB#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'id=.hidden' + #10));
  Check('id '#$DA#$A6' '#$D3#$CB#$A6#$D3#$CE#$CF#$C0' '#$D2#$C9#$D3#$CB#$CF#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'id=a/b' + #10));
  Check('id ".." '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'id=..' + #10));
  Check('icon '#$DA#$A6' '#$DB#$CC#$D1#$C8#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(StringReplace(Base, 'icon=i', 'icon=../x', []) + 'id=a' + #10));
  Check('run '#$DA' '#$C4#$C9#$D3#$CB#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'id=a' + #10 + 'run=C:evil' + #10));
  Check('system '#$CE#$C5' '#$DE#$C9#$D3#$CC#$CF' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(StringReplace(Base, 'system=1', 'system=abc', []) + 'id=a' + #10));
  Check('system '#$DA' '#$D4#$D2#$D8#$CF#$C8' '#$DE#$C1#$D3#$D4#$C9#$CE' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(StringReplace(Base, 'system=1', 'system=1.2.3', []) + 'id=a' + #10));
  Check('system '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(StringReplace(Base, 'system=1', 'system=1000', []) + 'id=a' + #10));
  Check('system 0.1 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1' '#$CA' '#$C4#$C1#$A4' 1',
        CardParse(StringReplace(Base, 'system=1', 'system=0.1', []) + 'id=a' + #10, C, E) and (C.System = 1), E);
  Check('system 2.15 '#$C4#$C1#$A4' 2015',
        CardParse(StringReplace(Base, 'system=1', 'system=2.15', []) + 'id=a' + #10, C, E) and (C.System = 2015), E);
end;


procedure TestHostileInput;
var
  C: TCard;
  E, T, Line: string;
  I: LongInt;
begin
  T := Good + 'icon=i';
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$C2#$C5#$DA' LF '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', CardParse(T, C, E), E);

  T := StringReplace(Good, 'title='#$E7#$CF#$C4#$C9#$CE#$CE#$C9#$CB'',
    'title=' + StringOfChar('x', 65536), []) + 'icon=i' + #10;
  Check(#$D2#$D1#$C4#$CF#$CB' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$C1' '#$CE#$C1' 65536 '#$C2#$C1#$CA#$D4#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(T));

  T := 'card=1' + #10 + 'id='#$D0#$C1#$CB#$D5#$CE#$CF#$CB'' + #10 + 'version=1' + #10 +
       'title=T' + #10 + 'licence=L' + #10 + 'system=1' + #10 + 'icon=i' + #10;
  Check('Unicode '#$D5' '#$CD#$C1#$DB#$C9#$CE#$CE#$CF#$CD#$D5' ID '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(T));

  T := 'card=1' + #10 + 'id=bad' + #0 + 'id' + #10 + 'version=1' + #10 +
       'title=T' + #10 + 'licence=L' + #10 + 'system=1' + #10 + 'icon=i' + #10;
  Check('NUL '#$D5' '#$CD#$C1#$DB#$C9#$CE#$CE#$CF#$CD#$D5' ID '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(T));

  T := StringReplace(Good, 'system=0.1',
    'system=' + StringOfChar('9', 1000), []) + 'icon=i' + #10;
  Check(#$DE#$C9#$D3#$CC#$CF' '#$DA' 1000 '#$C3#$C9#$C6#$D2' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1'', Rejects(T));

  T := Good + 'icon=i' + #10 +
       'window.' + StringOfChar('9', 1000) + '.title=A' + #10;
  Check(#$A6#$CE#$C4#$C5#$CB#$D3' '#$D7#$A6#$CB#$CE#$C1' '#$DA' 1000 '#$C3#$C9#$C6#$D2' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(T));

  Line := 'rights.net=none' + #10;
  SetLength(T, Length(Line) * 100000);
  for I := 0 to 99999 do
    Move(Line[1], T[I * Length(Line) + 1], Length(Line));
  Check('100000 '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$C9#$C8' '#$CB#$CC#$C0#$DE#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'', Rejects(Good + 'icon=i' + #10 + T));
end;

procedure TestWindows;
var
  C: TCard;
  E, Base: string;
begin
  Base := Good + 'icon=i' + #10;
  Check(#$D7#$A6#$CB#$CE#$CF' '#$DA' '#$D2#$CF#$DA#$CD#$A6#$D2#$CF#$CD' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'',
        CardParse(Base + 'window.1.title='#$F7#$A6#$CB#$CE#$CF'' + #10 + 'window.1.size=120x90' + #10 + 'window.1.resize=yes' + #10 +
                  'window.1.desk-icon=no' + #10, C, E), E);
  Check(#$D7#$A6#$CB#$CE#$CF': '#$D2#$CF#$DA#$CD#$A6#$D2', resize '#$A6' desk-icon '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$A6'',
        (C.WinCount = 1) and (C.Win[0].W = 120) and (C.Win[0].H = 90) and C.Win[0].Resize and (not C.Win[0].DeskIcon));
  Check(#$D7#$A6#$CB#$CE#$CF' '#$C2#$C5#$DA' size '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'window.1.title=A' + #10));
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$CE#$C5' WxH '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'window.1.title=A' + #10 + 'window.1.size=120' + #10));
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'window.1.title=A' + #10 + 'window.1.size=5000x90' + #10));
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$DA#$C1#$CD#$C1#$CC#$C9#$CA' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'window.1.title=A' + #10 + 'window.1.size=8x90' + #10));
  Check(#$CE#$D5#$CD#$C5#$D2#$C1#$C3#$A6#$D1' '#$D7#$A6#$CB#$CF#$CE' '#$DA' '#$C4#$A6#$D2#$CB#$CF#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'window.2.title=A' + #10 + 'window.2.size=100x100' + #10));
  Check(#$D7#$A6#$CB#$CE#$CF' 9 '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'window.9.title=A' + #10 + 'window.9.size=100x100' + #10));
  Check('resize '#$CE#$C5' yes/no '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'window.1.title=A' + #10 + 'window.1.size=100x100' + #10 + 'window.1.resize=maybe' + #10));
end;

procedure TestMenus;
var
  C: TCard;
  E, Base: string;
begin
  Base := Good + 'icon=i' + #10;
  Check(#$CD#$C5#$CE#$C0' '#$DA' '#$D0#$D5#$CE#$CB#$D4#$C1#$CD#$C9' '#$CA' '#$D2#$CF#$DA#$C4#$A6#$CC#$D8#$CE#$C9#$CB#$CF#$CD' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'',
        CardParse(Base + 'menu.1.title='#$E6#$C1#$CA#$CC'' + #10 + 'menu.1.item.1='#$F7#$A6#$C4#$CB#$D2#$C9#$D4#$C9'|Ctrl+O|file.open' + #10 +
                  'menu.1.item.2=-' + #10 + 'menu.1.item.3='#$FA#$C1#$CB#$D2#$C9#$D4#$C9'|Ctrl+W|window.close' + #10, C, E), E);
  Check(#$CD#$C5#$CE#$C0': '#$D0#$D5#$CE#$CB#$D4#$C9' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$A6'',
        (C.MenuCount = 1) and (C.Menu[0].Count = 3) and (C.Menu[0].Items[0].Text = #$F7#$A6#$C4#$CB#$D2#$C9#$D4#$C9'') and
        (C.Menu[0].Items[0].Hint = 'Ctrl+O') and (C.Menu[0].Items[0].Command = 'file.open') and
        C.Menu[0].Items[1].Separator and (C.Menu[0].Items[2].Command = 'window.close'));
  Check(#$D0#$D5#$CE#$CB#$D4' '#$C2#$C5#$DA' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'menu.1.title='#$E6'' + #10 + 'menu.1.item.1=A|B' + #10));
  Check(#$D0#$D5#$CE#$CB#$D4' '#$DA' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CD' '#$D4#$C5#$CB#$D3#$D4#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'menu.1.title='#$E6'' + #10 + 'menu.1.item.1=|B|cmd' + #10));
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'menu.1.title='#$E6'' + #10 + 'menu.1.item.1=A|B|do it' + #10));
  Check(#$D0#$D5#$CE#$CB#$D4#$C9' '#$DA' '#$C4#$A6#$D2#$CF#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'',
        Rejects(Base + 'menu.1.title='#$E6'' + #10 + 'menu.1.item.2=A|B|cmd' + #10));
  Check(#$D0#$D5#$CE#$CB#$D4#$C9' '#$C2#$C5#$DA' title '#$CD#$C5#$CE#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'', Rejects(Base + 'menu.1.item.1=A|B|cmd' + #10));
  Check(#$D0#$D5#$CE#$CB#$D4' 17 '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'menu.1.title='#$E6'' + #10 + 'menu.1.item.17=A|B|cmd' + #10));
end;

procedure TestRights;
var
  C: TCard;
  E, Base: string;
begin
  Base := Good + 'icon=i' + #10;
  Check(#$D0#$D2#$C1#$D7#$C1' '#$DA' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB#$D5' '#$D0#$D2#$C9#$CA#$CD#$C1#$C0#$D4#$D8#$D3#$D1'',
        CardParse(Base + 'rights.screen=own-window' + #10 + 'rights.keyboard=when-focused' + #10 +
                  'rights.clock=read' + #10 + 'rights.files=ask' + #10 + 'rights.net=none' + #10, C, E), E);
  Check(#$D0#$D2#$C1#$D7#$C1' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$A6'',
        (C.Rights[crScreen] = 'own-window') and (C.Rights[crKeyboard] = 'when-focused') and
        (C.Rights[crClock] = 'read') and (C.Rights[crFiles] = 'ask') and (C.Rights[crNet] = 'none'));
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$D0#$D2#$C1#$D7#$CF' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'rights.camera=yes' + #10));
  Check(#$CE#$C5#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$C5' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$D0#$D2#$C1#$D7#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'rights.net=full' + #10));
  Check(#$D0#$D2#$C1#$D7#$CF' '#$C2#$C5#$DA' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1' '#$CE#$C1' '#$CD#$C5#$D2#$C5#$D6#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'rights.net=any' + #10));
  Check('CardRightAllowed '#$DA#$CE#$C1#$A4' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB'',
        CardRightAllowed(crFiles, 'own-folder') and (not CardRightAllowed(crClock, 'write')) and
        (CardRightName(crNet) = 'net'));
  Check('opens: '#$D2#$CF#$DA#$DB#$C9#$D2#$C5#$CE#$CE#$D1' '#$D0#$D2#$C9#$CA#$CD#$C1#$C0#$D4#$D8#$D3#$D1'', CardParse(Base + 'opens=txt,md,nar' + #10, C, E), E);
  Check('opens: '#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$D2#$CF#$DA#$DB#$C9#$D2#$C5#$CE#$CE#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'opens=txt,,md' + #10));
  Check('opens: '#$DA' '#$CB#$D2#$C1#$D0#$CB#$CF#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Rejects(Base + 'opens=.txt' + #10));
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
  Check(#$DA#$CE#$C1#$DE#$CF#$CB' 32x32 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', CardIconParse(Full, Ic, E), E);
  Check(#$DA#$CE#$C1#$DE#$CF#$CB': '#$D2#$D1#$C4#$CB#$C9' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$A6'', (Length(Ic[0]) = CardIconSize) and (Ic[31][1] = '.'));
  Check(#$DA#$CE#$C1#$DE#$CF#$CB' '#$DA' CRLF '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', CardIconParse(StringReplace(Full, #10, #13#10, [rfReplaceAll]), Ic, E), E);
  Check(#$DA#$CE#$C1#$DE#$CF#$CB' '#$DA' 31 '#$D2#$D1#$C4#$CB#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not CardIconParse(Copy(Full, 1, Length(Full) - (CardIconSize + 1)), Ic, E));
  Check(#$DA#$CE#$C1#$DE#$CF#$CB' '#$DA' 33 '#$D2#$D1#$C4#$CB#$C1#$CD#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not CardIconParse(Full + Row('.'), Ic, E));
  Check(#$DA#$CE#$C1#$DE#$CF#$CB' '#$DA' '#$C4#$CF#$D7#$C7#$C9#$CD' '#$D2#$D1#$C4#$CB#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not CardIconParse('.' + Full, Ic, E));
  Check(#$DA#$CE#$C1#$DE#$CF#$CB' '#$DA' '#$DE#$D5#$D6#$C9#$CD' '#$D3#$C9#$CD#$D7#$CF#$CC#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        not CardIconParse(StringReplace(Full, '.', 'x', []), Ic, E));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DA#$CE#$C1#$DE#$CF#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not CardIconParse('', Ic, E));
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
    WriteLn('  SKIP  '#$D2#$C5#$C1#$CC#$D8#$CE#$C1' '#$CB#$C1#$D2#$D4#$CB#$C1' "'#$E7#$CF#$C4#$C9#$CE#$CE#$C9#$CB#$C1'": '#$DA#$C1#$D0#$D5#$D3#$CB' '#$CE#$C5' '#$DA' '#$CB#$CF#$D2#$C5#$CE#$D1' '#$D2#$C5#$D0#$CF#$DA#$C9#$D4#$CF#$D2#$A6#$C0'');
    Exit;
  end;
  Check(#$D2#$C5#$C1#$CC#$D8#$CE#$C1' '#$CB#$C1#$D2#$D4#$CB#$C1' "'#$E7#$CF#$C4#$C9#$CE#$CE#$C9#$CB#$C1'" '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$D0#$D2#$C1#$D7#$C9#$CC#$C1'', CardParse(T, C, E), E);
  Check(#$D2#$C5#$C1#$CC#$D8#$CE#$C1' '#$CB#$C1#$D2#$D4#$CB#$C1': id, '#$D7#$A6#$CB#$CE#$CF', '#$CD#$C5#$CE#$C0', '#$D0#$D2#$C1#$D7#$C1'',
        (C.Id = 'hodynnyk') and (C.WinCount = 1) and (C.MenuCount = 1) and (C.Menu[0].Count = 4) and
        (C.Rights[crClock] = 'read') and (C.Rights[crNet] = 'none') and (C.Rights[crFiles] = 'none'));
  Check(#$D2#$C5#$C1#$CC#$D8#$CE#$C9#$CA' '#$DA#$CE#$C1#$DE#$CF#$CB' "'#$E7#$CF#$C4#$C9#$CE#$CE#$C9#$CB#$C1'" '#$CD#$C1#$A4' 32x32',
        ReadAll(Dir + C.Icon, T) and CardIconParse(T, Ic, E), E);
end;

begin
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
  WriteLn(Checks - Failures, ' '#$DA' ', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  if Failures > 0 then
    Halt(1);
end.
