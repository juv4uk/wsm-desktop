{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест захисту в╕кна редактора в╕д випадкового закриття.

  Перев╕ря╓ те, чого не було: хрестик в╕кна закривав редактор ╕з
  незбереженими зм╕нами, тод╕ як клав╕атурний шлях ╖х захищав. Людина
  втрачала роботу, не отримавши жодного попередження. }
program vy_editor_close_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_wm, vy_editor, vy_editor_host, vy_editbuf, vy_out;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;
  Idx, Before: LongInt;
  B: PEditBuf;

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

{ Кл╕к по хрестику в╕кна Idx - прямокутник узятий ╕з само╖ реал╕зац╕╖
  (X у [X+W-11, X+W-4), Y у [Y+1, Y+8)). }
procedure ClickClose(Id: LongInt);
begin
  WmPointerDown(Wm, Wm.Win[Id].X + Wm.Win[Id].W - 8, Wm.Win[Id].Y + 4, Damage);
end;

begin
  Checks := 0;
  Failed := 0;

  WmInit(Wm, 640, 400);
  SetLength(Damage, 0);
  EditorHostBind;
  EditorOpenMemory(Wm, 'demo.pas', 'unit Demo;'#10'end.'#10, Damage);

  { Одразу п╕сля в╕дкриття редактор - верхн╓ в╕кно. WindowIndex не
    експортований з vy_editor, тому беремо його прямо з менеджера. }
  Idx := Wm.Count - 1;
  Check(Idx >= 0, #$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF'');
  B := EditorBuffer;
  Check(B <> nil, #$C2#$D5#$C6#$C5#$D2' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'');

  { 1. Незм╕нений документ закривати можна - ╕накше захист заважав би
       звичайн╕й робот╕. }
  Check(not EditModified(B^), #$D3#$D7#$A6#$D6#$C9#$CA' '#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4' '#$CE#$C5' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$CF' '#$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CD'');
  Check(EditorCloseAllowedFor(Wm, Idx, Damage),
    #$CE#$C5#$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CA': '#$DA#$C1#$CB#$D2#$C9#$D4#$C9' '#$CD#$CF#$D6#$CE#$C1'');

  { 2. Зм╕нений - не можна. }
  { EditSetText завантажу╓ ц╕лий буфер ╕ навмисно лиша╓ його
    НЕзм╕неним - це в╕дкриття файла, не правка. Щоб д╕йсно зм╕нити,
    треба вставити символ, як це робить людина. }
  EditType(B^, 'X');
  Check(EditModified(B^), #$D0#$A6#$D3#$CC#$D1' '#$D0#$D2#$C1#$D7#$CB#$C9' '#$C2#$D5#$C6#$C5#$D2' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$CF' '#$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CD'');
  Check(not EditorCloseAllowedFor(Wm, Idx, Damage),
    #$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CA': '#$DA#$C1#$CB#$D2#$C9#$D4#$C9' '#$EE#$E5' '#$CD#$CF#$D6#$CE#$C1'');

  { 3. Перев╕рка прив'язана до КОНКРЕТНОГО в╕кна: чужий ╕ндекс не
       блоку╓ться, нав╕ть коли буфер зм╕нений. Саме цього не вм╕ла
       стара EditorCloseAllowed - вона дивилась лише на активне в╕кно. }
  Check(EditorCloseAllowedFor(Wm, Idx + 1, Damage),
    #$DE#$D5#$D6#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$CE#$C5' '#$C2#$CC#$CF#$CB#$D5#$A4#$D4#$D8#$D3#$D1' '#$DA#$CD#$A6#$CE#$C1#$CD#$C9' '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2#$C1'');
  Check(EditorCloseAllowedFor(Wm, -1, Damage),
    #$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$CE#$C5' '#$C2#$CC#$CF#$CB#$D5#$A4#$D4#$D8#$D3#$D1'');

  { 4. П╕сля збереження - знову можна. Доводить, що заборона прив'язана
       до EditModified, а не до самого факту в╕дкритого редактора. }
  EditMarkSaved(B^);
  Check(EditorCloseAllowedFor(Wm, Idx, Damage),
    #$D0#$A6#$D3#$CC#$D1' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CE#$D1': '#$DA#$C1#$CB#$D2#$C9#$D4#$C9' '#$CD#$CF#$D6#$CE#$C1'');

  { 5. Головне: хрестик б╕льше не закрива╓ зм╕нений редактор. }
  { Знову EditType, а не EditSetText: завантаження тексту лиша╓ буфер
    незм╕неним, ╕ тод╕ перев╕рявся б не захист, а його в╕дсутн╕сть. }
  EditType(B^, 'Y');
  Before := Wm.Count;
  ClickClose(Idx);
  Check(Wm.Count = Before, #$C8#$D2#$C5#$D3#$D4#$C9#$CB' '#$CE#$C5' '#$DA#$C1#$CB#$D2#$C9#$D7' '#$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CA' '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2'');
  Check(Pos(#$EE#$C5#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$A6'', EditorStatusText) > 0,
    #$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$CE#$C1#$DA#$C9#$D7#$C1#$A4' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5'');

  { 6. А збережений - закрива╓. ╤накше захист перетворився б на пастку. }
  B := EditorBuffer;
  EditMarkSaved(B^);
  Before := Wm.Count;
  ClickClose(Idx);
  Check(Wm.Count = Before - 1, #$C8#$D2#$C5#$D3#$D4#$C9#$CB' '#$DA#$C1#$CB#$D2#$C9#$D7' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C9#$CA' '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2'');

  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Failed);
  if Failed = 0 then
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK')
  else
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
end.
