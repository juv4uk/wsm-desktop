{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест кл╕ку по д╕агностиц╕: виб╕р у списку веде на рядок ╕ стовпець (#1474).

  Перев╕ря╓ться те, що людина бачить очима: п╕сля клацання по помилц╕ курсор
  сто╖ть р╕вно там, де сказав комп╕лятор. А якщо файл зм╕нено й не збережено -
  редактор не стриба╓ в ╕нший файл ╕ чесно каже, що спершу треба зберегти. }
program vy_editor_diag_goto_selftest;

{$mode objfpc}{$H+}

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
  Checks := 0;
  Failed := 0;
  WmInit(Wm, 480, 270);
  SetLength(Damage, 0);
  EditorHostBind;

  EditorOpenMemory(Wm, 'demo.pas', Source, Damage);
  Check(EditorIsActive(Wm), #$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF);

  { 1. Д╕агностики з виводу комп╕лятора накопичуються. }
  EditorBuildStarted(Wm, Damage);
  EditorBuildOutputLine('demo.pas(3,5) Error: '#$DD#$CF#$D3#$D8' '#$CE#$C5' '#$D4#$C1#$CB, Wm, Damage);
  EditorBuildOutputLine('demo.pas(6,3) Warning: '#$A6' '#$D4#$C1#$CB' '#$D4#$C5#$D6, Wm, Damage);
  Check(EditorDiagnosticCount = 2, #$C4#$D7#$A6' '#$C4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$CB#$C9' '#$DA' '#$C4#$D7#$CF#$C8' '#$D2#$D1#$C4#$CB#$A6#$D7' '#$D7#$C9#$D7#$CF#$C4#$D5);

  { FPC нумеру╓ рядки й стовпц╕ з 1, а буфер - з 0: EditorApplyPendingGoto
    в╕дн╕ма╓ одиницю. Тому д╕агностика 3:5 ставить курсор на 2:4. }
  { 2. Кл╕к по перш╕й веде р╕вно туди, де сказав комп╕лятор. }
  EditorNavigateTo('demo.pas', 3, 5, Wm, Damage);
  Check((CursorLine = 2) and (CursorCol = 4), #$D0#$C5#$D2#$DB#$C1' '#$C4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$CB#$C1' 3:5 '#$2D#$3E' '#$CB#$D5#$D2#$D3#$CF#$D2' 2:4');

  { 3. Кл╕к по друг╕й веде на 6:3. }
  EditorNavigateTo('demo.pas', 6, 3, Wm, Damage);
  Check((CursorLine = 5) and (CursorCol = 2), #$C4#$D2#$D5#$C7#$C1' '#$C4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$CB#$C1' 6:3 '#$2D#$3E' '#$CB#$D5#$D2#$D3#$CF#$D2' 5:2');

  { 4. Порожн╕й шлях означа╓ "той самий файл". }
  EditorNavigateTo('', 2, 1, Wm, Damage);
  Check((CursorLine = 1) and (CursorCol = 0), #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8' '#$2D#$3E' '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC);

  { 5. Стовпець за к╕нцем рядка не виносить курсор за меж╕ буфера. }
  EditorNavigateTo('demo.pas', 2, 999, Wm, Damage);
  Check(CursorLine = 1, #$D3#$D4#$CF#$D7#$D0#$C5#$C3#$D8' '#$DA#$C1' '#$CB#$A6#$CE#$C3#$C5#$CD' '#$D2#$D1#$C4#$CB#$C1' '#$CC#$C9#$DB#$C1#$A4' '#$CB#$D5#$D2#$D3#$CF#$D2' '#$D5' '#$D4#$CF#$CD#$D5' '#$D6' '#$D2#$D1#$C4#$CB#$D5);

  { 6. ╤нший файл при незм╕неному буфер╕ - це запит на в╕дкриття, а не стрибок. }
  EditorNavigateTo('other.pas', 4, 2, Wm, Damage);
  Check(EditorTakeIORequest(Kind, IO) and (Kind = eioOpen) and (IO = 'other.pas'),
    #$A6#$CE#$DB#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$2D#$3E' '#$DA#$C1#$D0#$C9#$D4' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9' '#$CA#$CF#$C7#$CF);

  { 7. А якщо буфер зм╕нено й не збережено - редактор в╕дмовля╓ться стрибати. }
  EditorHandleKey(Wm, Ord('x'), 0, Damage);
  Check(EditModified(EditorBuffer^), #$C2#$D5#$C6#$C5#$D2' '#$D3#$D0#$D2#$C1#$D7#$C4#$A6' '#$DA#$CD#$A6#$CE#$C5#$CE#$CF);
  EditorNavigateTo('third.pas', 1, 1, Wm, Damage);
  Check(EditorStatusText = #$F3#$D0#$C5#$D2#$DB#$D5' '#$DA#$C2#$C5#$D2#$C5#$D6#$A6#$D4#$D8' '#$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC,
    #$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CA' '#$C2#$D5#$C6#$C5#$D2' '#$2D#$3E' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$DA' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1#$CD);
  Check(not EditorTakeIORequest(Kind, IO), #$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$DA#$C1#$D0#$C9#$D4#$D5' '#$CE#$C1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$CE#$C5#$CD#$C1#$A4);

  WriteLn(#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$CF#$CD#$C9#$CC#$CF#$CB': ', Failed);
  if Failed > 0 then
    Halt(1);
end.
