{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Каркас програм: програма з каркасу одразу ма╓ в╕кно, стр╕чку меню, клав╕ш╕ й вуса.
  З параметром --selftest ФАЙЛ.pbm додатково збер╕га╓ кадр ╕з вусами. }
program vy_app_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

uses
  cwstring, SysUtils, vy_region, vy_frame, vy_cells, vy_events, vy_cmd, vy_core,
  vy_wm, vy_scene, vy_star, vy_app, vy_lichylnyk, vy_desk_app, vy_editor, vy_out;

var
  Wm: TWm;
  F: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Checks, Fails: LongInt;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Send(const E: TEvent);
begin
  CoreHandle(Wm, Reg, E, Dmg);
end;

{ Команда пункту меню активно╖ програми за п╕дписом; MiDisabled - 100 означа╓ "нема". }
function MenuCmd(const Text: string): LongInt;
var
  M, I, A: LongInt;
begin
  Result := -100;
  A := ActiveApp(Wm);
  for M := 0 to 9 do
    for I := 0 to Wm.Apps[A].MenuCount[M] - 1 do
      if Wm.Apps[A].MenuItems[M, I].Text = Text then
        Exit(Wm.Apps[A].MenuItems[M, I].Cmd);
end;

procedure Nothing;
begin
end;

procedure BlankDraw(var G: TCellGrid);
begin
  GridClear(G);
end;

var
  P, W, X, Y, Q, R, S, I: LongInt;
  LongText: string;
begin
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, F);
  Check(#$D3#$D4#$A6#$CC': '#$C7#$CC#$CF#$C2#$C1#$CC#$D8#$CE#$C1' power-'#$C7#$D2#$D5#$D0#$C1' '#$D0#$D2#$C9#$D3#$D5#$D4#$CE#$D1' '#$CA' '#$C2#$C5#$DA' backend-'#$C1' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1'',
    (Wm.Apps[0].MenuCount[0] = 4) and
    (Wm.Apps[0].MenuItems[0, 2].Text = #$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9'') and
    (Wm.Apps[0].MenuItems[0, 2].Cmd = MiDisabled) and
    (Wm.Apps[0].MenuItems[0, 2].Hint = #$F0#$CF#$D4#$D2#$A6#$C2#$CE#$C5' '#$D1#$C4#$D2#$CF'') and
    (Wm.Apps[0].MenuItems[0, 3].Text = #$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9'') and
    (Wm.Apps[0].MenuItems[0, 3].Cmd = MiDisabled));
  P := LichylnykRegister;
  Check(#$EC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB', '#$F3#$D4#$A6#$CC', '#$E4#$C9#$D3#$CB#$C9', '#$F3#$CC#$D5#$D6#$C2#$C9' '#$CA' '#$ED#$C5#$D2#$C5#$D6#$C1' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$A6'',
    (P = AppFirstUser) and (AppCount = 5) and (DeskApp = AppFirstUser + 1));
  Check(#$F3#$D4#$A6#$CC' '#$A4' '#$D7' '#$DA#$C1#$C7#$C1#$CC#$D8#$CE#$CF#$CD#$D5' '#$CD#$C5#$CE#$C0' '#$DA#$C1#$D0#$D5#$D3#$CB#$D5'',
    MenuCmd(#$F3#$D4#$A6#$CC'...') = CmdLaunch + 1);
  Check(#$D0#$D5#$CE#$CB#$D4' '#$DA#$C1#$D0#$D5#$D3#$CB#$D5' '#$D7' '#$CD#$C5#$CE#$C0' '#$D3#$D4#$CF#$CC#$D5'', MenuCmd(#$EC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB'...') = CmdLaunch);

  AppOpen(Wm, P, Dmg);
  Check(#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$CA' '#$D7#$CC#$C1#$D3#$CE#$C1' '#$D3#$D4#$D2#$A6#$DE#$CB#$C1' '#$CD#$C5#$CE#$C0'', (WmFindApp(Wm, P) >= 0) and
    (ActiveApp(Wm) = P) and (MenuCmd(#$E4#$CF#$C4#$C1#$D4#$C9' '#$CF#$C4#$C9#$CE'') = CmdAppBase + 1));
  Check(#$D0#$D5#$CE#$CB#$D4' '#$C2#$C5#$DA' '#$DA#$CD#$A6#$D3#$D4#$D5' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C9#$CA'', MenuCmd(#$F7#$A6#$C4#$CE#$D1#$D4#$C9' '#$CF#$C4#$C9#$CE'') = MiDisabled);
  Check(#$C7#$CC#$CF#$C2#$C1#$CC#$D8#$CE#$C1' power-'#$C7#$D2#$D5#$D0#$C1' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$DA' '#$D7#$A6#$CB#$CE#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'',
    (MenuCmd(#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9'') = MiDisabled) and
    (MenuCmd(#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9'') = MiDisabled));
  Check(#$D3#$C9#$D3#$D4#$C5#$CD#$C1' '#$C4#$CF#$C4#$C1#$A4' "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D7#$A6#$CB#$CE#$CF'"', MenuCmd(#$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D7#$A6#$CB#$CE#$CF'') = cmClose);

  Send(MakeKey(kUp, 0));
  Send(MakeKey(kUp, 0));
  Check(#$D7#$CC#$C1#$D3#$CE#$A6' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'', LichylnykValue = 2);
  Check(#$D3#$D4#$C1#$CE' '#$CD#$C5#$CE#$C0' '#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CF'', MenuCmd(#$F7#$A6#$C4#$CE#$D1#$D4#$C9' '#$CF#$C4#$C9#$CE'') = CmdAppBase + 2);

  WmPostAppCmd(Wm, P, CmdAppBase + 1);
  Send(MakeKey(kLayout, 0));
  Send(MakeMouse(evMouseMove, 5, 200));
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CD#$C5#$CE#$C0' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1'', LichylnykValue = 3);

  Send(MakeKey(Ord('n'), modCtrl));
  Check(#$D3#$CB#$CF#$D2#$CF#$DE#$C5#$CE#$CE#$D1' '#$DA' '#$CD#$C5#$CE#$C0'', LichylnykValue = 0);

  W := WmFindApp(Wm, P);
  X := Wm.Win[W].X + Wm.Win[W].W div 2;
  Y := Wm.Win[W].Y + Wm.Win[W].H div 2;
  Send(MakeMouse(evMouseMenu, X, Y));
  Check(#$D7#$D5#$D3#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$CC#$C9#$DB#$C5' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$A6' '#$C4#$A6#$A7'', Wm.StarOpen and (Wm.StarMenu[0] = stMenuApp) and
    (StarItemCount(stMenuApp) = 1) and (StarItem(stMenuApp, 0).Text = #$E4#$CF#$C4#$C1#$D4#$C9' '#$CF#$C4#$C9#$CE''));
  Send(MakeMouse(evMouseMove, X + StarTipDX[1], Y + StarTipDY[1]));
  if (ParamCount >= 2) then
  begin
    WmPaintAll(Wm, F);
    Check(#$DA#$CE#$A6#$CD#$CF#$CB' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$CF'', WritePbm(F, ParamStr(2)) = '');
  end;
  Send(MakeMouse(evMouseUp, X + StarTipDX[1], Y + StarTipDY[1]));
  Check(#$C4#$A6#$C0' '#$DA' '#$D7#$D5#$D3#$C1' '#$D7#$C9#$CB#$CF#$CE#$C1#$CE#$CF'', (LichylnykValue = 1) and not Wm.StarOpen);

  Check(#$CE#$C5#$DA#$C1#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$D5' '#$CB#$CF#$CD#$C2#$A6#$CE#$C1#$C3#$A6#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
    not AppAction(P, 'count.bad', #$F0#$D2#$C1#$D7#$CB#$C1'', #$F0#$CF#$C7#$C1#$CE#$C1'', 'alt+f4', @Nothing) and (AppError <> ''));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$D5' '#$CB#$CF#$CD#$C2#$A6#$CE#$C1#$C3#$A6#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
    not AppAction(P, 'count.dup', #$F0#$D2#$C1#$D7#$CB#$C1'', #$E4#$D5#$C2#$CC#$D8'', 'ctrl+n', @Nothing) and (AppError <> ''));

  WmCloseTop(Wm, Dmg);
  Send(MakeKey(kUp, 0));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CE#$C5' '#$C4#$CF#$C8#$CF#$C4#$D1#$D4#$D8'', LichylnykValue = 1);

  { Наявн╕ програми з власним в╕кном: та сама стр╕чка меню й вуса. }
  Check(#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF'', EditorRequestOpen(Wm, 'zrazok.pas', Dmg));
  WmMenuReload(Wm);
  Check(#$CD#$C5#$CE#$C0' '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2#$C1' '#$DA' '#$CB#$C1#$D2#$CB#$C1#$D3#$D5'', AppDeclared(AppEditor) and
    (MenuCmd(#$FA#$A6#$C2#$D2#$C1#$D4#$C9'') = EditorCmdBuild) and (MenuCmd(#$F7#$D3#$D4#$C1#$D7#$C9#$D4#$C9'') = EditorCmdPaste) and
    (MenuCmd(#$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D7#$A6#$CB#$CE#$CF'') = cmClose) and (MenuCmd(#$F5#$D7#$C1#$C7#$C1'...') = cmAttention));
  W := WmFindApp(Wm, AppEditor);
  X := Wm.Win[W].X + Wm.Win[W].W div 2;
  Y := Wm.Win[W].Y + Wm.Win[W].H div 2;
  Send(MakeMouse(evMouseMenu, X, Y));
  { "Зберегти" нема╓ навмисно: файл щойно в╕дкрито, зм╕н нема╓, ╕ пункт, що
    н╕чого не зробить, у вуса не потрапля╓ (меню збира╓ лише доступн╕ д╕╖). }
  Check(#$D7#$D5#$D3#$C1' '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2#$C1': '#$CF#$C2#$D2#$C1#$CE#$A6' '#$C4#$A6#$A7'', Wm.StarOpen and (StarItemCount(stMenuApp) = 4) and
    (StarItem(stMenuApp, 0).Text = #$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'') and (StarItem(stMenuApp, 3).Text = #$FA#$A6#$C2#$D2#$C1#$D4#$C9''));
  Send(MakeMouse(evMouseMove, X + StarTipDX[1], Y + StarTipDY[1]));
  Send(MakeMouse(evMouseUp, X + StarTipDX[1], Y + StarTipDY[1]));
  Check(#$D7#$D5#$D3' '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2#$C1' '#$D3#$D4#$C1#$D7#$C9#$D4#$D8' '#$CA#$CF#$C7#$CF' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$D7' '#$DE#$C5#$D2#$C7#$D5'', (Wm.AppCmdN = 1) and
    (Wm.AppCmdApp[0] = AppEditor) and (Wm.AppCmdId[0] = EditorCmdCopy));

  { Граничн╕ контракти Lisa-под╕бно╖ стр╕чки меню:
    ре╓страц╕я не може усп╕шно приховати д╕ю, яку не вм╕щу╓ меню. }
  LongText := StringOfChar('N', 32);
  Check(#$C4#$CF#$D7#$C7#$C1' '#$CE#$C1#$DA#$D7#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    AppDefine(LongText, 2, 2, @BlankDraw) < 0);
  Q := AppDefine(#$ED#$C5#$D6#$C1' '#$E6#$C1#$CA#$CC'', 2, 2, @BlankDraw);
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$CD#$C5#$D6#$A6' '#$E6#$C1#$CA#$CC' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', Q = AppFirstUser + 5);
  LongText := StringOfChar('M', 32);
  Check(#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CD#$C5#$CE#$C0' '#$D0#$CF#$CE#$C1#$C4' 31 '#$C2#$C1#$CA#$D4' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not AppAction(Q, 'long.menu', LongText, #$E4#$A6#$D1'', '', @Nothing) and (AppError <> ''));
  LongText := StringOfChar('C', 64);
  Check(#$D0#$A6#$C4#$D0#$C9#$D3' '#$CD#$C5#$CE#$C0' '#$D0#$CF#$CE#$C1#$C4' 63 '#$C2#$C1#$CA#$D4#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not AppAction(Q, 'long.caption', #$E6#$C1#$CA#$CC'', LongText, '', @Nothing) and (AppError <> ''));
  LongText := StringOfChar('i', 64);
  Check(#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$D0#$CF#$CE#$C1#$C4' 63 '#$C2#$C1#$CA#$D4#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not AppAction(Q, LongText, #$E6#$C1#$CA#$CC'', #$E4#$A6#$D1'', '', @Nothing) and (AppError <> ''));

  for I := 1 to 11 do
    Check(#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4#$D4#$D8#$D3#$D1' '#$D0#$D5#$CE#$CB#$D4' '#$E6#$C1#$CA#$CC' ' + IntToStr(I),
      AppAction(Q, 'file.' + IntToStr(I), #$E6#$C1#$CA#$CC'', #$F0#$D5#$CE#$CB#$D4' ' + IntToStr(I), '', @Nothing));
  Check(#$D0#$D5#$CE#$CB#$D4' '#$D0#$CF#$CE#$C1#$C4' '#$CD#$A6#$D3#$D4#$CB#$A6#$D3#$D4#$D8' '#$E6#$C1#$CA#$CC' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not AppAction(Q, 'file.overflow', #$E6#$C1#$CA#$CC'', #$FA#$C1#$CA#$D7#$C9#$CA' '#$D0#$D5#$CE#$CB#$D4'', '', @Nothing) and
    (AppError <> ''));
  AppBuildMenu(Wm, Q);
  Check(#$E6#$C1#$CA#$CC' '#$D2#$C5#$DA#$C5#$D2#$D7#$D5#$A4' '#$CD#$A6#$D3#$C3#$C5' '#$C4#$CC#$D1' power-'#$C7#$D2#$D5#$D0#$C9' '#$CA' '#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$D7#$A6#$CB#$CE#$C1'',
    Wm.Apps[Q].MenuCount[0] = MenuItemMax);
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D7#$CC#$C1#$D3#$CE#$C9#$CA' '#$D0#$D5#$CE#$CB#$D4' '#$E6#$C1#$CA#$CC' '#$CE#$C5' '#$DA#$C1#$C7#$D5#$C2#$C9#$D7#$D3#$D1'',
    Wm.Apps[Q].MenuItems[0, 10].Text = #$F0#$D5#$CE#$CB#$D4' 11');
  Check(#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' '#$C4#$A6#$A7' '#$C4#$CF#$C4#$C1#$CE#$A6' '#$D0#$A6#$D3#$CC#$D1' '#$D7#$CC#$C1#$D3#$CE#$C9#$C8' '#$CB#$CF#$CD#$C1#$CE#$C4'',
    (Wm.Apps[Q].MenuItems[0, 12].Text = #$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9'') and
    (Wm.Apps[Q].MenuItems[0, 12].Cmd = MiDisabled) and
    (Wm.Apps[Q].MenuItems[0, 13].Text = #$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9'') and
    (Wm.Apps[Q].MenuItems[0, 13].Cmd = MiDisabled));

  R := AppDefine(#$ED#$C5#$D6#$C1' '#$D2#$C9#$D3#$CF#$CB'', 2, 2, @BlankDraw);
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$CD#$C5#$D6#$A6' '#$D2#$C9#$D3#$CF#$CB' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', R = AppFirstUser + 6);
  for I := 1 to 8 do
    Check(#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4#$D4#$D8#$D3#$D1' '#$D0#$D5#$CE#$CB#$D4' '#$A6#$CE#$D3#$D4#$D2#$D5#$CD#$C5#$CE#$D4#$A6#$D7' ' + IntToStr(I),
      AppAction(R, 'tool.' + IntToStr(I), #$B6#$CE#$D3#$D4#$D2#$D5#$CD#$C5#$CE#$D4#$C9'',
        #$B6#$CE#$D3#$D4#$D2#$D5#$CD#$C5#$CE#$D4' ' + IntToStr(I), '', @Nothing));
  for I := 1 to 4 do
  begin
    AppSeparator(R);
    Check(#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4#$D4#$D8#$D3#$D1' '#$D0#$D5#$CE#$CB#$D4' '#$D0#$A6#$D3#$CC#$D1' '#$D2#$C9#$D3#$CB#$C9' ' + IntToStr(I),
      AppAction(R, 'tool.sep.' + IntToStr(I), #$B6#$CE#$D3#$D4#$D2#$D5#$CD#$C5#$CE#$D4#$C9'',
        #$F0#$A6#$D3#$CC#$D1' '#$D2#$C9#$D3#$CB#$C9' ' + IntToStr(I), '', @Nothing));
  end;
  AppSeparator(R);
  Check(#$D2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE' '#$D7#$D2#$C1#$C8#$CF#$D7#$D5#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$CC#$A6#$CD#$A6#$D4#$A6' '#$CD#$C5#$CE#$C0'',
    not AppAction(R, 'tool.overflow', #$B6#$CE#$D3#$D4#$D2#$D5#$CD#$C5#$CE#$D4#$C9'', #$FA#$C1#$CA#$D7#$C9#$CA' '#$D0#$D5#$CE#$CB#$D4'', '', @Nothing) and
    (AppError <> ''));
  AppBuildMenu(Wm, R);
  Check(#$CD#$C5#$CE#$C0' '#$A6#$CE#$D3#$D4#$D2#$D5#$CD#$C5#$CE#$D4#$A6#$D7' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$D5#$A4' 16 '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$A6#$D7'',
    Wm.Apps[R].MenuCount[1] = MenuItemMax);
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D0#$D5#$CE#$CB#$D4' '#$D0#$A6#$D3#$CC#$D1' '#$D2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE#$C1' '#$CE#$C5' '#$DA#$C1#$C7#$D5#$C2#$C9#$D7#$D3#$D1'',
    Wm.Apps[R].MenuItems[1, 15].Text = #$F0#$A6#$D3#$CC#$D1' '#$D2#$C9#$D3#$CB#$C9' 4');

  S := AppDefine(#$ED#$C5#$D6#$C1' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$A6#$D7'', 2, 2, @BlankDraw);
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$CD#$C5#$D6#$A6' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$A6#$D7' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', S = AppFirstUser + 7);
  for I := 1 to MenuTitles - 2 do
    Check(#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4#$D4#$D8#$D3#$D1' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' ' + IntToStr(I),
      AppAction(S, 'header.' + IntToStr(I), #$F2#$CF#$DA#$C4#$A6#$CC' ' + IntToStr(I),
        #$F0#$D5#$CE#$CB#$D4' ' + IntToStr(I), '', @Nothing));
  Check(#$C4#$C5#$D7''''#$D1#$D4#$C9#$CA' '#$D7#$CC#$C1#$D3#$CE#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not AppAction(S, 'header.overflow', #$F2#$CF#$DA#$C4#$A6#$CC' 9', #$FA#$C1#$CA#$D7#$C9#$CA' '#$D0#$D5#$CE#$CB#$D4'', '', @Nothing) and
    (AppError <> ''));
  AppBuildMenu(Wm, S);
  for I := 1 to MenuTitles - 2 do
    Check(#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C9#$CA' ' + IntToStr(I),
      Wm.Apps[S].MenuName[I] = #$F2#$CF#$DA#$C4#$A6#$CC' ' + IntToStr(I));
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CD' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C5' '#$CD#$C5#$CE#$C0' '#$F7#$A6#$CB#$CE#$CF'',
    Wm.Apps[S].MenuName[MenuTitles - 1] = #$F7#$A6#$CB#$CE#$CF'');

  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$CE#$C5#$D7#$C4#$C1#$DE': ', Fails);
  if Fails > 0 then
    Halt(1);
end.
