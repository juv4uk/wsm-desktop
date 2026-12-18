{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка парсера налаштувань. Перев╕ря╓ лише текстовий контракт:
  жодного файлу не чита╓ й не запису╓, глобальн╕ налаштування не застосову╓.
}
program vy_settings_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_settings, vy_access;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
    if Detail <> '' then
      WriteLn('        ', Detail);
  end;
end;

procedure InitPrefs(out P: TPrefs);
var
  I: LongInt;
begin
  FillChar(P, SizeOf(P), 0);
  AccessFull(P.Access);            { як у систем╕: типово агентов╕ дозволено все }
  for I := Low(P.IconX) to High(P.IconX) do
  begin
    P.IconX[I] := -1;
    P.IconY[I] := -1;
  end;
end;

function SamePrefs(const A, B: TPrefs): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if (A.Screen.Canvas <> B.Screen.Canvas) or
     (A.Screen.ScaleSel <> B.Screen.ScaleSel) or
     (A.KeyDelay <> B.KeyDelay) or
     (A.KeyRate <> B.KeyRate) or
     (A.MouseDouble <> B.MouseDouble) or
     (A.MouseSpeed <> B.MouseSpeed) or
     (A.ClockFmt <> B.ClockFmt) or
     (A.DeskBg <> B.DeskBg) or
     (A.DeskNeg <> B.DeskNeg) or
     (A.DeskIcons <> B.DeskIcons) or
     (A.Seed <> B.Seed) then
    Exit;
  for I := Low(A.IconX) to High(A.IconX) do
    if (A.IconX[I] <> B.IconX[I]) or (A.IconY[I] <> B.IconY[I]) then
      Exit;
  Result := True;
end;

procedure CheckRejected(const Name, Input: string; var Cfg: TPrefs);
var
  Before: TPrefs;
  ErrorText: string;
begin
  Before := Cfg;
  ErrorText := SettingsParse(Input, Cfg);
  Check(Name + ': '#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$D0#$CF#$D7#$C5#$D2#$CE#$D5#$D4#$C1'', ErrorText <> '', ErrorText);
  Check(Name + ': '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$A6' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$A6'', SamePrefs(Cfg, Before));
end;

procedure CheckAccepted(const Name, Input: string; var Cfg: TPrefs);
var
  ErrorText: string;
begin
  ErrorText := SettingsParse(Input, Cfg);
  Check(Name, ErrorText = '', ErrorText);
end;

var
  Cfg, Decoded: TPrefs;
  Input, Serialized, ErrorText: string;
  Before: TPrefs;
begin
  InitPrefs(Cfg);

  WriteLn('== '#$EE#$C9#$D6#$CE#$A6' '#$CD#$C5#$D6#$A6' ==');
  Input :=
    '# '#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2'' + LineEnding +
    'version=1' + LineEnding +
    'screen.canvas=0' + LineEnding +
    'screen.scale=0' + LineEnding +
    'keyboard.delay=0' + LineEnding +
    'keyboard.rate=0' + LineEnding +
    'mouse.double=0' + LineEnding +
    'mouse.speed=0' + LineEnding +
    'clock.format=0' + LineEnding +
    'desk.background=0' + LineEnding +
    'desk.negative=0' + LineEnding +
    'seed.value=0' + LineEnding +
    'icon.0.x=0' + LineEnding +
    'icon.0.y=0' + LineEnding;
  CheckAccepted(#$CE#$D5#$CC#$D8#$CF#$D7#$A6' '#$C4#$CF#$D0#$D5#$D3#$D4#$C9#$CD#$A6' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$D0#$D2#$C9#$CA#$CD#$C1#$C0#$D4#$D8#$D3#$D1'', Input, Cfg);
  Check(#$CD#$A6#$CE#$A6#$CD#$C1#$CC#$D8#$CE#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$D0#$CF#$CC#$CF#$D4#$CE#$C1'', Cfg.Screen.Canvas = 0);
  Check(#$C1#$D7#$D4#$CF#$CD#$C1#$D4#$C9#$DE#$CE#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2'', Cfg.Screen.ScaleSel = 0);
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C5' '#$DA#$C5#$D2#$CE#$CF'', Cfg.Seed = 0);
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$A6' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C9' '#$A6#$CB#$CF#$CE#$CB#$C9'', (Cfg.IconX[0] = 0) and (Cfg.IconY[0] = 0));

  WriteLn('== '#$F7#$C5#$D2#$C8#$CE#$A6' '#$CD#$C5#$D6#$A6' ==');
  Input :=
    'version=1' + LineEnding +
    'screen.canvas=2' + LineEnding +
    'screen.scale=4' + LineEnding +
    'keyboard.delay=3' + LineEnding +
    'keyboard.rate=2' + LineEnding +
    'mouse.double=3' + LineEnding +
    'mouse.speed=3' + LineEnding +
    'clock.format=2' + LineEnding +
    'desk.background=1' + LineEnding +
    'desk.negative=1' + LineEnding +
    'desk.icons=1' + LineEnding +
    'seed.value=2147483647' + LineEnding +
    'icon.6.x=100000' + LineEnding +
    'icon.6.y=100000' + LineEnding;
  CheckAccepted(#$CD#$C1#$CB#$D3#$C9#$CD#$C1#$CC#$D8#$CE#$A6' '#$C4#$CF#$D0#$D5#$D3#$D4#$C9#$CD#$A6' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$D0#$D2#$C9#$CA#$CD#$C1#$C0#$D4#$D8#$D3#$D1'', Input, Cfg);
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$D0#$CF#$CC#$CF#$D4#$CE#$C1'', Cfg.Screen.Canvas = 2);
  Check(#$CE#$C1#$CA#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2'', Cfg.Screen.ScaleSel = 4);
  Check(#$CE#$C1#$CA#$C2#$A6#$CC#$D8#$DB#$C5' '#$DA#$C5#$D2#$CE#$CF'', Cfg.Seed = 2147483647);
  Check(#$D3#$D4#$C9#$CC#$D8' '#$DA#$CE#$C1#$DE#$CB#$A6#$D7' '#$DA' '#$C4#$C9#$DA#$C5#$D2#$C9#$CE#$C7#$CF#$CD' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', Cfg.DeskIcons = 1);
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CB#$C1' '#$CE#$C1' '#$C7#$D2#$C1#$CE#$C9#$DE#$CE#$C9#$C8' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C1#$C8'',
    (Cfg.IconX[6] = 100000) and (Cfg.IconY[6] = 100000));

  WriteLn('== '#$EE#$C5#$D7#$A6#$C4#$CF#$CD#$A6' '#$D0#$CF#$CC#$D1' '#$CA' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D7#$D7#$A6#$C4' ==');
  Before := Cfg;
  ErrorText := SettingsParse('', Cfg);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D7#$D7#$A6#$C4' '#$CE#$C5' '#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$CF#$C0'', ErrorText = '', ErrorText);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D7#$D7#$A6#$C4' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1'', SamePrefs(Cfg, Before));
  ErrorText := SettingsParse('# '#$CC#$C9#$DB#$C5' '#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2'' + LineEnding +
    'future.preference=opaque' + LineEnding, Cfg);
  Check(#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2#$A6' '#$CA' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$A6' '#$D0#$CF#$CC#$D1' '#$A6#$C7#$CE#$CF#$D2#$D5#$C0#$D4#$D8#$D3#$D1'', ErrorText = '', ErrorText);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$D0#$CF#$CC#$C5' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D7#$A6#$C4#$CF#$CD#$A6' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1'', SamePrefs(Cfg, Before));

  WriteLn('== '#$EF#$C2#$A6#$D2#$D7#$C1#$CE#$A6' '#$CA' '#$C8#$C9#$C2#$CE#$A6' '#$DA#$C1#$D0#$C9#$D3#$C9' ==');
  CheckRejected(#$D2#$D1#$C4#$CF#$CB' '#$C2#$C5#$DA' '#$DA#$CE#$C1#$CB#$C1' '#$D2#$A6#$D7#$CE#$CF#$D3#$D4#$A6'', 'screen.canvas', Cfg);
  CheckRejected(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CB#$CC#$C0#$DE'', '=1', Cfg);
  CheckRejected(#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1'', 'screen.canvas=', Cfg);
  CheckRejected(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C1' '#$D7#$C5#$D2#$D3#$A6#$D1'', 'version=', Cfg);
  CheckRejected(#$CE#$C5#$DE#$C9#$D3#$CC#$CF#$D7#$C1' '#$D7#$C5#$D2#$D3#$A6#$D1'', 'version=abc', Cfg);
  CheckRejected(#$D7#$C5#$D2#$D3#$A6#$D1' '#$CE#$C9#$D6#$DE#$C5' '#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$D7#$C1#$CE#$CF#$A7'', 'version=0', Cfg);
  CheckRejected(#$D7#$C5#$D2#$D3#$A6#$D1' '#$D7#$C9#$DD#$C5' '#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$D7#$C1#$CE#$CF#$A7'', 'version=2', Cfg);
  CheckRejected(#$D0#$CF#$CC#$CF#$D4#$CE#$CF' '#$CE#$C9#$D6#$DE#$C5' '#$CD#$C5#$D6#$A6'', 'screen.canvas=-1', Cfg);
  CheckRejected(#$D0#$CF#$CC#$CF#$D4#$CE#$CF' '#$D7#$C9#$DD#$C5' '#$CD#$C5#$D6#$A6'', 'screen.canvas=3', Cfg);
  CheckRejected(#$CE#$C5#$DE#$C9#$D3#$CC#$CF#$D7#$C5' '#$D0#$CF#$CC#$CF#$D4#$CE#$CF'', 'screen.canvas=large', Cfg);
  CheckRejected(#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$CE#$C9#$D6#$DE#$C5' '#$CD#$C5#$D6#$A6'', 'screen.scale=-1', Cfg);
  CheckRejected(#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$D7#$C9#$DD#$C5' '#$CD#$C5#$D6#$A6'', 'screen.scale=5', Cfg);
  CheckRejected(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$D7#$C9#$C2#$A6#$D2' '#$DA#$C1#$D4#$D2#$C9#$CD#$CB#$C9'', 'keyboard.delay=', Cfg);
  CheckRejected(#$DA#$C1#$D4#$D2#$C9#$CD#$CB#$C1' '#$D7#$C9#$DD#$C5' '#$CD#$C5#$D6#$A6'', 'keyboard.delay=4', Cfg);
  CheckRejected(#$D4#$C5#$CD#$D0' '#$D7#$C9#$DD#$C5' '#$CD#$C5#$D6#$A6'', 'keyboard.rate=3', Cfg);
  CheckRejected(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$CB#$CC#$A6#$CB' '#$D7#$C9#$DD#$C5' '#$CD#$C5#$D6#$A6'', 'mouse.double=4', Cfg);
  CheckRejected(#$DB#$D7#$C9#$C4#$CB#$A6#$D3#$D4#$D8' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB#$C1' '#$D7#$C9#$DD#$C5' '#$CD#$C5#$D6#$A6'', 'mouse.speed=4', Cfg);
  CheckRejected(#$C6#$CF#$D2#$CD#$C1#$D4' '#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB#$C1' '#$D7#$C9#$DD#$C5' '#$CD#$C5#$D6#$A6'', 'clock.format=3', Cfg);
  CheckRejected(#$D2#$C5#$D6#$C9#$CD' '#$C6#$CF#$CE#$D5' '#$D7#$C9#$DD#$C5' '#$CD#$C5#$D6#$A6'', 'desk.background=4', Cfg);
  CheckRejected(#$D3#$D4#$C9#$CC#$D8' '#$DA#$CE#$C1#$DE#$CB#$A6#$D7' '#$D7#$C9#$DD#$C5' '#$CD#$C5#$D6#$A6'', 'desk.icons=2', Cfg);
  CheckRejected(#$CE#$C5#$DE#$C9#$D3#$CC#$CF#$D7#$C9#$CA' '#$D3#$D4#$C9#$CC#$D8' '#$DA#$CE#$C1#$DE#$CB#$A6#$D7'', 'desk.icons=x', Cfg);
  CheckRejected(#$CE#$C5#$D0#$D2#$C9#$D0#$D5#$D3#$D4#$C9#$CD#$C9#$CA' '#$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8' '#$CE#$C5#$C7#$C1#$D4#$C9#$D7#$D5'', 'desk.negative=2', Cfg);
  CheckRejected(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C5' '#$DA#$C5#$D2#$CE#$CF'', 'seed.value=-1', Cfg);
  CheckRejected(#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$DA#$C5#$D2#$CE#$C1'', 'seed.value=2147483648', Cfg);
  CheckRejected(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C1' '#$A6#$CB#$CF#$CE#$CB#$C9'', 'icon.6.x=-1', Cfg);
  CheckRejected(#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C1' '#$A6#$CB#$CF#$CE#$CB#$C9' '#$D7#$C9#$DD#$C5' '#$CD#$C5#$D6#$A6'', 'icon.6.y=100001', Cfg);
  CheckRejected(#$CE#$CF#$CD#$C5#$D2' '#$A6#$CB#$CF#$CE#$CB#$C9' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9'', 'icon.7.x=0', Cfg);
  CheckRejected(#$CE#$C5#$DE#$C9#$D3#$CC#$CF#$D7#$C9#$CA' '#$CE#$CF#$CD#$C5#$D2' '#$A6#$CB#$CF#$CE#$CB#$C9'', 'icon.x=0', Cfg);

  WriteLn('== '#$E1#$D4#$CF#$CD#$C1#$D2#$CE#$A6#$D3#$D4#$D8' '#$D2#$CF#$DA#$C2#$CF#$D2#$D5' ==');
  CheckRejected(#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$D0#$A6#$D3#$CC#$D1' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$CF#$C7#$CF' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3#$C1'',
    'screen.canvas=0' + LineEnding + 'screen.scale=5', Cfg);

  WriteLn('== '#$F3#$C5#$D2#$A6#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$D1' '#$D4#$C1' '#$DA#$D7#$CF#$D2#$CF#$D4#$CE#$C9#$CA' '#$D2#$CF#$DA#$C2#$A6#$D2' ==');
  InitPrefs(Cfg);
  Cfg.Screen.Canvas := 1;
  Cfg.Screen.ScaleSel := 2;
  Cfg.KeyDelay := 2;
  Cfg.KeyRate := 1;
  Cfg.MouseDouble := 3;
  Cfg.MouseSpeed := 2;
  Cfg.ClockFmt := 1;
  Cfg.DeskBg := 1;
  Cfg.DeskNeg := 1;
  Cfg.DeskIcons := 1;
  Cfg.Seed := 2147483647;
  Cfg.IconX[2] := 50;
  Cfg.IconY[2] := 75;
  Cfg.IconX[6] := 100000;
  Cfg.IconY[6] := 100000;
  Serialized := SettingsSerialize(Cfg);

  InitPrefs(Decoded);
  ErrorText := SettingsParse(Serialized, Decoded);
  Check(#$D3#$C5#$D2#$A6#$C1#$CC#$A6#$DA#$CF#$D7#$C1#$CE#$C9#$CA' '#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4' '#$DA#$CE#$CF#$D7#$D5' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'', ErrorText = '', ErrorText);
  Check(#$D3#$C5#$D2#$A6#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$D1' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$D7#$D3#$A6' '#$D0#$CF#$CC#$D1'', SamePrefs(Cfg, Decoded));
  Check(#$D3#$C5#$D2#$A6#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$D1' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$D3#$D4#$C9#$CC#$D8' '#$DA#$CE#$C1#$DE#$CB#$A6#$D7' '#$DA' '#$C4#$C9#$DA#$C5#$D2#$C9#$CE#$C7#$CF#$CD'', Decoded.DeskIcons = 1);

  { доступ агента (MCP): входить у файл налаштувань ╕ чита╓ться назад суворо }
  InitPrefs(Decoded);
  Check(#$C4#$CF#$D3#$D4#$D5#$D0' '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD': '#$D5#$D3#$C5' '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF'',
        AccessDecide(Decoded.Access, arFiles, True) = adAllow);
  Cfg.Access := Decoded.Access;
  AccessSet(Cfg.Access, arFiles, alNone, asGui);
  AccessSet(Cfg.Access, arNet, alAsk, asGui);
  Serialized := SettingsSerialize(Cfg);
  InitPrefs(Decoded);
  ErrorText := SettingsParse(Serialized, Decoded);
  Check(#$DA#$D7#$D5#$D6#$C5#$CE#$C9#$CA' '#$C4#$CF#$D3#$D4#$D5#$D0' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1#$DA#$C1#$C4'', (ErrorText = '') and
        (AccessDecide(Decoded.Access, arFiles, False) = adDeny) and
        (AccessDecide(Decoded.Access, arNet, True) = adAsk) and
        (AccessDecide(Decoded.Access, arScreen, False) = adAllow), ErrorText);
  InitPrefs(Decoded);
  ErrorText := SettingsParse('access.agent.files='#$D5#$D3#$C5'' + LineEnding, Decoded);
  Check(#$C8#$C9#$C2#$CE#$C9#$CA' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$C4#$CF#$D3#$D4#$D5#$D0#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$C6#$C1#$CA#$CC', '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$CF'',
        (ErrorText <> '') and (AccessDecide(Decoded.Access, arFiles, True) = adAllow));
  ErrorText := SettingsParse('access.agent.nothing=full' + LineEnding, Decoded);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$D0#$D2#$C1#$D7#$CF' '#$C4#$CF#$D3#$D4#$D5#$D0#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$C6#$C1#$CA#$CC'', ErrorText <> '');

  { Кошик: режим ╕ меж╕. }
  InitPrefs(Cfg);
  Cfg.TrashMode := 2;
  Cfg.TrashMaxMB := 250;
  Cfg.TrashMaxItems := 40;
  Serialized := SettingsSerialize(Cfg);
  InitPrefs(Decoded);
  ErrorText := SettingsParse(Serialized, Decoded);
  Check(#$EB#$CF#$DB#$C9#$CB': '#$D2#$C5#$D6#$C9#$CD' '#$A6' '#$CD#$C5#$D6#$A6' '#$DE#$C9#$D4#$C1#$C0#$D4#$D8#$D3#$D1' '#$CE#$C1#$DA#$C1#$C4'', (ErrorText = '') and
        (Decoded.TrashMode = 2) and (Decoded.TrashMaxMB = 250) and
        (Decoded.TrashMaxItems = 40), ErrorText);
  InitPrefs(Decoded);
  Check(#$EB#$CF#$DB#$C9#$CB': '#$D2#$C5#$D6#$C9#$CD' '#$D0#$CF#$DA#$C1' 0..2 '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
        SettingsParse('trash.mode=3' + LineEnding, Decoded) <> '');
  Check(#$EB#$CF#$DB#$C9#$CB': '#$CD#$A6#$CE#$D5#$D3#$CF#$D7#$C1' '#$CD#$C5#$D6#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'',
        SettingsParse('trash.max_mb=-1' + LineEnding, Decoded) <> '');
  Check(#$EB#$CF#$DB#$C9#$CB': '#$CE#$C5#$DE#$C9#$D3#$CC#$CF#$D7#$C1' '#$CD#$C5#$D6#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'',
        SettingsParse('trash.max_items='#$C2#$C1#$C7#$C1#$D4#$CF'' + LineEnding, Decoded) <> '');
  InitPrefs(Decoded);
  Decoded.TrashMode := 1;
  ErrorText := SettingsParse('# '#$C2#$C5#$DA' '#$CB#$CC#$C0#$DE#$A6#$D7' '#$D3#$CD#$A6#$D4#$CE#$C9#$CB#$C1'' + LineEnding, Decoded);
  Check(#$EB#$CF#$DB#$C9#$CB': '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6' '#$CB#$CC#$C0#$DE#$A6' '#$CC#$C9#$DB#$C1#$C0#$D4#$D8' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1'', (ErrorText = '') and
        (Decoded.TrashMode = 1));

  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, '; '#$D0#$CF#$CD#$C9#$CC#$CF#$CB': ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_SETTINGS_SELFTEST_OK');
end.
