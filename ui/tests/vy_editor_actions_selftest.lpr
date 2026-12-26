{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест стану пунктів меню редактора (#1700).

  Меню має показувати сірим те, що нічого не зробить: "Скасувати" без історії,
  "Зупинити" поза збиранням. Перевіряємо саме стан у моделі дій, а не напис. }
program vy_editor_actions_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Checks := 0;
  Failed := 0;
  WmInit(Wm, 480, 270);
  SetLength(Damage, 0);
  EditorHostBind;

  { 1. Порожній буфер: ні скасовувати, ні повторювати, ні зберігати. }
  EditorOpenMemory(Wm, '', '', Damage);
  Check(not Enabled('editor.undo'), 'порожній буфер: "Скасувати" недоступне');
  Check(not Enabled('editor.redo'), 'порожній буфер: "Повторити" недоступне');
  Check(not Enabled('editor.save'), 'порожній буфер: "Зберегти" недоступне');

  { 2. Після набору з'являється що скасовувати й що зберігати. }
  EditorHandleKey(Wm, Ord('a'), 0, Damage);
  Check(Enabled('editor.undo'), 'після набору: "Скасувати" доступне');
  Check(Enabled('editor.save'), 'після набору: "Зберегти" доступне');
  Check(not Enabled('editor.redo'), 'після набору: "Повторити" ще недоступне');

  { 3. Після скасування з'являється що повторювати. }
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(Enabled('editor.redo'), 'після скасування: "Повторити" доступне');

  { 4. Під час збирання "Зібрати" сіре, а "Зупинити" - ні. }
  EditorBuildStarted(Wm, Damage);
  Check(not Enabled('editor.build'), 'під час збирання: "Зібрати" недоступне');
  Check(Enabled('editor.stop'), 'під час збирання: "Зупинити" доступне');
  Check(not Enabled('editor.run'), 'під час збирання: "Запустити" недоступне');

  { 5. Після завершення - навпаки. }
  EditorBuildFinished(0, False, Wm, Damage);
  Check(Enabled('editor.build'), 'після збирання: "Зібрати" знову доступне');
  Check(not Enabled('editor.stop'), 'після збирання: "Зупинити" недоступне');

  WriteLn('перевірок: ', Checks, ', помилок: ', Failed);
  if Failed > 0 then
    Halt(1);
end.
