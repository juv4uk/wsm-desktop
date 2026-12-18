{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест пошуку д╕й: набрав слово - знайшов команду (#1703). }
program vy_actions_search_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_actions, vy_actions_search;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function AddAction(var R: TActionRegistry; const Id, Caption: string;
  Enabled: Boolean): LongInt;
var
  Spec: TActionSpec;
  Err: TActionError;
begin
  Spec.Identifier := Id;
  Spec.Caption := Caption;
  Spec.Shortcut.Present := False;
  Spec.Shortcut.Key := 0;
  Spec.Shortcut.Modifiers := 0;
  if Enabled then
  begin
    Spec.Availability := aaEnabled;
    Spec.DisabledReason := '';
  end
  else
  begin
    Spec.Availability := aaDisabled;
    Spec.DisabledReason := #$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$CF;
  end;
  Spec.Checked := False;
  Spec.Group := 'test';
  Spec.Order := R.Count;
  Spec.Contexts := [acDesk];
  if ActionRegistryRegister(R, Spec, Err) then
    Result := R.Count - 1
  else
    Result := -1;
end;

var
  R: TActionRegistry;
  S: TActionSearchResult;
  LongQuery: string;
begin
  Failures := 0;
  ActionRegistryInit(R);

  AddAction(R, 'fm.copy', #$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9, True);
  AddAction(R, 'fm.paste', #$F7#$D3#$D4#$C1#$D7#$C9#$D4#$C9, True);
  AddAction(R, 'fm.move', #$F0#$C5#$D2#$C5#$CD#$A6#$D3#$D4#$C9#$D4#$C9, True);
  AddAction(R, 'system.shutdown', #$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9, True);
  AddAction(R, 'system.reboot', #$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9, False);

  { 1. Порожн╕й запит - порожн╕й результат, а не вс╕ д╕╖. }
  S := ActionSearch(R, '');
  Check(S.Count = 0, #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DA#$C1#$D0#$C9#$D4' '#$2D#$3E' '#$CE#$A6#$DE#$CF#$C7#$CF);
  LongQuery := StringOfChar('x', ActionSearchQueryMax + 1);
  S := ActionSearch(R, LongQuery);
  Check(S.Count = 0, #$DA#$C1#$D0#$C9#$D4' '#$D0#$CF#$CE#$C1#$C4' 63 '#$D3#$C9#$CD#$D7#$CF#$CC#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1);

  { 2. Точний зб╕г з п╕дписом. }
  S := ActionSearch(R, #$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9);
  Check(S.Count = 1, #$D4#$CF#$DE#$CE#$C9#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3' '#$2D#$3E' '#$CF#$C4#$CE#$C1' '#$C4#$A6#$D1);
  Check(R.Items[S.Hits[0].Index].Identifier = 'fm.copy', #$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' fm.copy');

  { 3. Зб╕г з початку п╕дпису. }
  S := ActionSearch(R, #$F0#$C5#$D2#$C5);
  Check(S.Count = 2, #$22#$F0#$C5#$D2#$C5#$22' '#$2D#$3E' '#$C4#$D7#$A6' '#$C4#$A6#$A7' ('#$F0#$C5#$D2#$C5#$CD#$A6#$D3#$D4#$C9#$D4#$C9', '#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9')');

  { 4. Пошук за ╕дентиф╕катором. }
  S := ActionSearch(R, 'system.');
  Check(S.Count = 2, #$22'system.'#$22' '#$2D#$3E' '#$CF#$C2#$C9#$C4#$D7#$A6' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' '#$C4#$A6#$A7);

  { 5. Рег╕стр ASCII не ма╓ значення. }
  S := ActionSearch(R, 'SYSTEM.SHUTDOWN');
  Check(S.Count >= 1, #$D7#$C5#$CC#$C9#$CB#$A6' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$D4#$C5#$D6' '#$DA#$CE#$C1#$C8#$CF#$C4#$D1#$D4#$D8);
  Check(R.Items[S.Hits[0].Index].Identifier = 'system.shutdown', #$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CE#$D1);

  { 6. Нема╓ зб╕гу - порожньо. }
  S := ActionSearch(R, #$C4#$D2#$D5#$CB#$C1#$D2#$CB#$C1);
  Check(S.Count = 0, #$CE#$C5#$CD#$C1#$A4' '#$DA#$C2#$A6#$C7#$D5' '#$2D#$3E' '#$CE#$A6#$DE#$CF#$C7#$CF);

  { 7. Недоступна д╕я знаходиться, але нижче доступних. }
  S := ActionSearch(R, #$F0#$C5#$D2#$C5);
  Check(S.Count = 2, #$CF#$C2#$C9#$C4#$D7#$A6' '#$22#$F0#$C5#$D2#$C5#$22' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF);
  Check(R.Items[S.Hits[0].Index].Availability = aaEnabled,
    #$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$C4#$A6#$D1' '#$D3#$D4#$CF#$A7#$D4#$D8' '#$D0#$C5#$D2#$DB#$CF#$C0);
  Check(R.Items[S.Hits[1].Index].Availability = aaDisabled,
    #$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$2D' '#$C4#$D2#$D5#$C7#$CF#$C0);

  { 8. Точний зб╕г кращий за зб╕г усередин╕. }
  S := ActionSearch(R, #$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9);
  Check(S.Count = 1, #$22#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9#$22' '#$2D#$3E' '#$CF#$C4#$CE#$C1' '#$C4#$A6#$D1);
  Check(S.Hits[0].Score > 0, #$CF#$C3#$A6#$CE#$CB#$C1' '#$C4#$CF#$C4#$C1#$D4#$CE#$C1);

  WriteLn('vy_actions_search selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
