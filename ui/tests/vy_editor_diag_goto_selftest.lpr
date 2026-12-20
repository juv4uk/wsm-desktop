{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест кл╕ку по д╕агностиц╕: виб╕р у списку веде на рядок ╕ стовпець (#1474).

  Перев╕ря╓ться те, що людина бачить очима: п╕сля клацання по помилц╕ курсор
  сто╖ть р╕вно там, де сказав комп╕лятор. А якщо файл зм╕нено й не збережено -
  редактор не стриба╓ в ╕нший файл ╕ чесно каже, що спершу треба зберегти. }
program vy_editor_diag_goto_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_region, vy_wm, vy_events, vy_editor, vy_editor_host, vy_editbuf, vy_frame;

const
  Source =
    'program Demo;'#10 +
    'var'#10 +
    '  Total: Integer;'#10 +
    'begin'#10 +
    '  Total := 42;'#10 +
    '  Total := Total + 1;'#10 +
    'end.'#10;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;
  Kind: TEditorIOKind;
  IO: string;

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

function CursorLine: LongInt;
begin
  Result := EditorBuffer^.Cursor.Line;
end;

function CursorCol: LongInt;
begin
  Result := EditorBuffer^.Cursor.Col;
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

  EditorOpenMemory(Wm, 'demo.pas', Source, Damage);
  Check(EditorIsActive(Wm), 'редактор в╕дкрито');

  { 1. Д╕агностики з виводу комп╕лятора накопичуються. }
  EditorBuildStarted(Wm, Damage);
  EditorBuildOutputLine('demo.pas(3,5) Error: щось не так', Wm, Damage);
  EditorBuildOutputLine('demo.pas(6,3) Warning: ╕ так теж', Wm, Damage);
  Check(EditorDiagnosticCount = 2, 'дв╕ д╕агностики з двох рядк╕в виводу');

  { FPC нумеру╓ рядки й стовпц╕ з 1, а буфер - з 0: EditorApplyPendingGoto
    в╕дн╕ма╓ одиницю. Тому д╕агностика 3:5 ставить курсор на 2:4. }
  { 2. Кл╕к по перш╕й веде р╕вно туди, де сказав комп╕лятор. }
  EditorNavigateTo('demo.pas', 3, 5, Wm, Damage);
  Check((CursorLine = 2) and (CursorCol = 4), 'перша д╕агностика 3:5 -> курсор 2:4');

  { 3. Кл╕к по друг╕й веде на 6:3. }
  EditorNavigateTo('demo.pas', 6, 3, Wm, Damage);
  Check((CursorLine = 5) and (CursorCol = 2), 'друга д╕агностика 6:3 -> курсор 5:2');

  { 4. Порожн╕й шлях означа╓ "той самий файл". }
  EditorNavigateTo('', 2, 1, Wm, Damage);
  Check((CursorLine = 1) and (CursorCol = 0), 'порожн╕й шлях -> поточний файл');

  { 5. Стовпець за к╕нцем рядка не виносить курсор за меж╕ буфера. }
  EditorNavigateTo('demo.pas', 2, 999, Wm, Damage);
  Check(CursorLine = 1, 'стовпець за к╕нцем рядка лиша╓ курсор у тому ж рядку');

  { 6. ╤нший файл при незм╕неному буфер╕ - це запит на в╕дкриття, а не стрибок. }
  EditorNavigateTo('other.pas', 4, 2, Wm, Damage);
  Check(EditorTakeIORequest(Kind, IO) and (Kind = eioOpen) and (IO = 'other.pas'),
    '╕нший файл -> запит в╕дкрити його');

  { 7. А якщо буфер зм╕нено й не збережено - редактор в╕дмовля╓ться стрибати. }
  EditorHandleKey(Wm, Ord('x'), 0, Damage);
  Check(EditModified(EditorBuffer^), 'буфер справд╕ зм╕нено');
  EditorNavigateTo('third.pas', 1, 1, Wm, Damage);
  Check(EditorStatusText = 'Спершу збереж╕ть зм╕нений файл',
    'зм╕нений буфер -> в╕дмова з поясненням');
  Check(not EditorTakeIORequest(Kind, IO), 'п╕сля в╕дмови запиту на в╕дкриття нема╓');

  WriteLn('перев╕рок: ', Checks, ', помилок: ', Failed);
  if Failed > 0 then
    Halt(1);
end.
