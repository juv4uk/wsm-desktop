{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест стану пункт╕в меню редактора (#1700).

  Меню ма╓ показувати с╕рим те, що н╕чого не зробить: "Скасувати" без ╕стор╕╖,
  "Зупинити" поза збиранням. Перев╕ря╓мо саме стан у модел╕ д╕й, а не напис. }
program vy_editor_actions_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Checks := 0;
  Failed := 0;
  WmInit(Wm, 480, 270);
  SetLength(Damage, 0);
  EditorHostBind;

  { 1. Порожн╕й буфер: н╕ скасовувати, н╕ повторювати, н╕ збер╕гати. }
  EditorOpenMemory(Wm, '', '', Damage);
  Check(not Enabled('editor.undo'), 'порожн╕й буфер: "Скасувати" недоступне');
  Check(not Enabled('editor.redo'), 'порожн╕й буфер: "Повторити" недоступне');
  Check(not Enabled('editor.save'), 'порожн╕й буфер: "Зберегти" недоступне');

  { 2. П╕сля набору з'явля╓ться що скасовувати й що збер╕гати. }
  EditorHandleKey(Wm, Ord('a'), 0, Damage);
  Check(Enabled('editor.undo'), 'п╕сля набору: "Скасувати" доступне');
  Check(Enabled('editor.save'), 'п╕сля набору: "Зберегти" доступне');
  Check(not Enabled('editor.redo'), 'п╕сля набору: "Повторити" ще недоступне');

  { 3. П╕сля скасування з'явля╓ться що повторювати. }
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(Enabled('editor.redo'), 'п╕сля скасування: "Повторити" доступне');

  { 4. П╕д час збирання "З╕брати" с╕ре, а "Зупинити" - н╕. }
  EditorBuildStarted(Wm, Damage);
  Check(not Enabled('editor.build'), 'п╕д час збирання: "З╕брати" недоступне');
  Check(Enabled('editor.stop'), 'п╕д час збирання: "Зупинити" доступне');
  Check(not Enabled('editor.run'), 'п╕д час збирання: "Запустити" недоступне');

  { 5. П╕сля завершення - навпаки. }
  EditorBuildFinished(0, False, Wm, Damage);
  Check(Enabled('editor.build'), 'п╕сля збирання: "З╕брати" знову доступне');
  Check(not Enabled('editor.stop'), 'п╕сля збирання: "Зупинити" недоступне');

  WriteLn('перев╕рок: ', Checks, ', помилок: ', Failed);
  if Failed > 0 then
    Halt(1);
end.
