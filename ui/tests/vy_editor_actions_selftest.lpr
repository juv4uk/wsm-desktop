{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест стану пункт╕в меню редактора (#1700).

  Меню ма╓ показувати с╕рим те, що н╕чого не зробить: "Скасувати" без ╕стор╕╖,
  "Зупинити" поза збиранням. Перев╕ря╓мо саме стан у модел╕ д╕й, а не напис. }
program vy_editor_actions_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_wm, vy_events, vy_editor, vy_editor_host, vy_editbuf,
  vy_frame, vy_app, vy_actions;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL ', Name);
  end;
end;

{ Чи доступний пункт меню програми-редактора. }
function Enabled(const Id: string): Boolean;
var
  R: TActionRegistry;
  I: LongInt;
begin
  Result := False;
  if not AppActionSnapshot(AppEditor, R) then
    Exit;
  I := ActionRegistryFindId(R, Id);
  Result := (I >= 0) and (R.Items[I].Availability = aaEnabled);
end;

begin
  Checks := 0;
  Failed := 0;
  WmInit(Wm, 480, 270);
  SetLength(Damage, 0);
  EditorHostBind;

  { 1. Порожн╕й буфер: н╕ скасовувати, н╕ повторювати, н╕ збер╕гати. }
  EditorOpenMemory(Wm, '', '', Damage);
  Check(not Enabled('editor.undo'), #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C2#$D5#$C6#$C5#$D2': '#$22#$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9#$22' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5);
  Check(not Enabled('editor.redo'), #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C2#$D5#$C6#$C5#$D2': '#$22#$F0#$CF#$D7#$D4#$CF#$D2#$C9#$D4#$C9#$22' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5);
  Check(not Enabled('editor.save'), #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C2#$D5#$C6#$C5#$D2': '#$22#$FA#$C2#$C5#$D2#$C5#$C7#$D4#$C9#$22' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5);

  { 2. П╕сля набору з'явля╓ться що скасовувати й що збер╕гати. }
  EditorHandleKey(Wm, Ord('a'), 0, Damage);
  Check(Enabled('editor.undo'), #$D0#$A6#$D3#$CC#$D1' '#$CE#$C1#$C2#$CF#$D2#$D5': '#$22#$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9#$22' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5);
  Check(Enabled('editor.save'), #$D0#$A6#$D3#$CC#$D1' '#$CE#$C1#$C2#$CF#$D2#$D5': '#$22#$FA#$C2#$C5#$D2#$C5#$C7#$D4#$C9#$22' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5);
  Check(not Enabled('editor.redo'), #$D0#$A6#$D3#$CC#$D1' '#$CE#$C1#$C2#$CF#$D2#$D5': '#$22#$F0#$CF#$D7#$D4#$CF#$D2#$C9#$D4#$C9#$22' '#$DD#$C5' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5);

  { 3. П╕сля скасування з'явля╓ться що повторювати. }
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(Enabled('editor.redo'), #$D0#$A6#$D3#$CC#$D1' '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1': '#$22#$F0#$CF#$D7#$D4#$CF#$D2#$C9#$D4#$C9#$22' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5);

  { 4. П╕д час збирання "З╕брати" с╕ре, а "Зупинити" - н╕. }
  EditorBuildStarted(Wm, Damage);
  Check(not Enabled('editor.build'), #$D0#$A6#$C4' '#$DE#$C1#$D3' '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1': '#$22#$FA#$A6#$C2#$D2#$C1#$D4#$C9#$22' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5);
  Check(Enabled('editor.stop'), #$D0#$A6#$C4' '#$DE#$C1#$D3' '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1': '#$22#$FA#$D5#$D0#$C9#$CE#$C9#$D4#$C9#$22' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5);
  Check(not Enabled('editor.run'), #$D0#$A6#$C4' '#$DE#$C1#$D3' '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1': '#$22#$FA#$C1#$D0#$D5#$D3#$D4#$C9#$D4#$C9#$22' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5);

  { 5. П╕сля завершення - навпаки. }
  EditorBuildFinished(0, False, Wm, Damage);
  Check(Enabled('editor.build'), #$D0#$A6#$D3#$CC#$D1' '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1': '#$22#$FA#$A6#$C2#$D2#$C1#$D4#$C9#$22' '#$DA#$CE#$CF#$D7#$D5' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5);
  Check(not Enabled('editor.stop'), #$D0#$A6#$D3#$CC#$D1' '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1': '#$22#$FA#$D5#$D0#$C9#$CE#$C9#$D4#$C9#$22' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5);

  WriteLn(#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$CF#$CD#$C9#$CC#$CF#$CB': ', Failed);
  if Failed > 0 then
    Halt(1);
end.
