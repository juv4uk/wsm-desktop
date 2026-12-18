{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест пошуку д╕й у вс╕х програмах каркаса. }
program vy_app_search_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_actions, vy_app, vy_cells;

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

{ TAppDraw = procedure(var G: TCellGrid) - сигнатура мусить зб╕гатися
  з vy_app.pas:43, ╕накше комп╕лятор не в╕зьме @BlankDraw. }
procedure BlankDraw(var G: TCellGrid); begin end;
procedure NoOp; begin end;

var
  A, B, C, D, E, F, I: LongInt;
  R: TAppSearchResult;
  Registry: TActionRegistry;
  HiddenSpec, FoundSpec: TActionSpec;
  Error: TActionError;
  Legacy: PActionRegistry;
  ProgramName: ShortString;
  CommandId: LongInt;
begin
  Failures := 0;

  A := AppDefine(#$F0#$C5#$D2#$DB#$C1'', 4, 2, @BlankDraw);
  B := AppDefine(#$E4#$D2#$D5#$C7#$C1'', 4, 2, @BlankDraw);
  Check((A > 0) and (B > 0), #$CF#$C2#$C9#$C4#$D7#$A6' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CF'');
  C := AppAdopt('System', 2, 0);
  Check(C = 2, #$CE#$C1#$D1#$D7#$CE#$D5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF' '#$D5' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C9#$CA' '#$D3#$CC#$CF#$D4'');
  Check(AppActionSnapshot(C, Registry) and (Registry.Count = 0),
    #$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C1' AppAdopt-'#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$DE#$C9#$D4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$C0' '#$D0#$D2#$CF#$A4#$CB#$C3#$A6#$C0' '#$EB#$D2#$CF#$CE#$C9'');

  { AppAction вимага╓ справжн╕й обробник: nil тут перев╕ряв би лише в╕дмову. }
  Check(AppAction(A, 'one.copy', #$E6#$C1#$CA#$CC'', #$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'', '', @NoOp),
    #$D0#$C5#$D2#$DB#$C1' '#$C4#$A6#$D1' '#$D0#$C5#$D2#$DB#$CF#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$C1'');
  Check(AppAction(A, 'one.paste', #$E6#$C1#$CA#$CC'', #$F7#$D3#$D4#$C1#$D7#$C9#$D4#$C9'', '', @NoOp),
    #$C4#$D2#$D5#$C7#$C1' '#$C4#$A6#$D1' '#$D0#$C5#$D2#$DB#$CF#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$C1'');
  Check(AppAction(B, 'two.copy', #$E6#$C1#$CA#$CC'', #$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'', '', @NoOp),
    #$C4#$A6#$D1' '#$C4#$D2#$D5#$C7#$CF#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$C1'');
  Check(AppCommand(C, 'system.copy', #$E6#$C1#$CA#$CC'', #$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'', '', 42),
    #$CB#$CF#$CD#$C1#$CE#$C4#$D5' AppAdopt-'#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF'');
  Check(AppCommandDispatch(C, 42),
    'AppAdopt-'#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$C4#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1' '#$DE#$C5#$D2#$C5#$DA' '#$EB#$D2#$CF#$CE#$D5'');
  Check(not AppCommandDispatch(C, 43),
    #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' AppAdopt-'#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CE#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1'');
  Check(not AppCommandDispatch(A, 42),
    'AppDefine-'#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CE#$C5' '#$CF#$C2#$C8#$CF#$C4#$C9#$D4#$D8' '#$D7#$CC#$C1#$D3#$CE#$C9#$CA' '#$DB#$CC#$D1#$C8' '#$D7#$C9#$CB#$CF#$CE#$C1#$CE#$CE#$D1'');
  Check(AppEnable(C, 'system.copy', False, #$D3#$C9#$D3#$D4#$C5#$CD#$C1' '#$D4#$C9#$CD#$DE#$C1#$D3#$CF#$D7#$CF' '#$DA#$C1#$CA#$CE#$D1#$D4#$C1''),
    #$D3#$C9#$D3#$D4#$C5#$CD#$CE#$D5' AppAdopt-'#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'');
  Check(not AppCommandDispatch(C, 42),
    #$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' AppAdopt-'#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$C2#$CC#$CF#$CB#$D5#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$CF#$C7#$CF' '#$CF#$C2#$D2#$CF#$C2#$CE#$C9#$CB#$C1'');
  Check(AppEnable(C, 'system.copy', True, ''),
    #$D3#$C9#$D3#$D4#$C5#$CD#$CE#$D5' AppAdopt-'#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$DA#$CE#$CF#$D7#$D5' '#$D7#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CF'');
  Check(AppEnable(B, 'two.copy', False, #$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$CF' '#$D7' '#$C3#$A6#$CA' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6''),
    #$C4#$A6#$C0' '#$C4#$D2#$D5#$C7#$CF#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'');

  { 1. Порожн╕й запит - н╕чого. }
  R := AppSearchActions('');
  Check(R.Count = 0, #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DA#$C1#$D0#$C9#$D4' -> '#$CE#$A6#$DE#$CF#$C7#$CF'');

  { Неопубл╕кована д╕я у зовн╕шньому ре╓стр╕ не повинна з'явитися в UI-пошуку. }
  Check(AppActionSnapshot(A, Registry),
    #$D0#$D2#$CF#$A4#$CB#$C3#$A6#$D1' '#$C4#$A6#$CA' '#$CB#$CF#$D2#$C9#$D3#$D4#$D5#$D7#$C1#$C3#$D8#$CB#$CF#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1'');
  HiddenSpec := Default(TActionSpec);
  HiddenSpec.Identifier := 'one.hidden';
  HiddenSpec.Caption := #$F0#$D2#$C9#$C8#$CF#$D7#$C1#$CE#$C1'';
  HiddenSpec.Availability := aaEnabled;
  HiddenSpec.Group := 'app';
  HiddenSpec.Order := 2;
  HiddenSpec.Contexts := [acWindow];
  Check(AppActionRegister(A, HiddenSpec, Error),
    #$CE#$C5#$D0#$D2#$C9#$D7''''#$D1#$DA#$C1#$CE#$D5' '#$C4#$A6#$C0' '#$C4#$CF#$C4#$C1#$CE#$CF' '#$C2#$C5#$DA#$D0#$CF#$D3#$C5#$D2#$C5#$C4#$CE#$D8#$CF' '#$C4#$CF' '#$EB#$D2#$CF#$CE#$C9'');
  Legacy := AppActionRegistry(A);
  Check(Legacy <> nil, #$DA#$C1#$D3#$D4#$C1#$D2#$A6#$CC#$C9#$CA' '#$DE#$C9#$D4#$C1#$DE' '#$CF#$D4#$D2#$C9#$CD#$D5#$A4' '#$CC#$C9#$DB#$C5' '#$D0#$D2#$CF#$A4#$CB#$C3#$A6#$C0' '#$EB#$D2#$CF#$CE#$C9'');
  if Legacy <> nil then
    Legacy^.Items[0].Caption := #$F0#$A6#$C4#$CD#$A6#$CE#$C5#$CE#$C9#$CA' '#$CC#$CF#$CB#$C1#$CC#$D8#$CE#$C9#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3'';
  Check(AppActionAt(A, 0, FoundSpec) and (FoundSpec.Caption = #$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9''),
    #$DA#$CD#$A6#$CE#$C1' legacy-'#$D0#$D2#$CF#$A4#$CB#$C3#$A6#$A7' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$CB#$C1#$CE#$CF#$CE#$A6#$DE#$CE#$D5' '#$C4#$A6#$C0' '#$EB#$D2#$CF#$CE#$C9'');
  R := AppSearchActions(#$F0#$D2#$C9#$C8#$CF#$D7#$C1#$CE#$C1'');
  Check(R.Count = 0, #$CE#$C5#$D0#$D2#$C9#$D7''''#$D1#$DA#$C1#$CE#$C1' '#$C4#$A6#$D1' '#$D0#$D2#$C9#$C8#$CF#$D7#$C1#$CE#$C1' '#$D7#$A6#$C4' '#$D0#$CF#$DB#$D5#$CB#$D5'');

  { 2. "Коп╕ювати" ╓ у двох AppDefine ╕ одн╕й AppAdopt-програм╕. }
  R := AppSearchActions(#$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'');
  Check(R.Count = 3, '"'#$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'" '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$D7' '#$D5#$D3#$A6#$C8' '#$D4#$D2#$D8#$CF#$C8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1#$C8'');
  Check((R.Hits[0].App = C) and (R.Hits[1].App = A) and
    (R.Hits[2].App = B), #$D3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' '#$CA' '#$CB#$CF#$D2#$C9#$D3#$D4#$D5#$D7#$C1#$C3#$D8#$CB#$A6' '#$D3#$CC#$CF#$D4#$C9' '#$CD#$C1#$C0#$D4#$D8' '#$D3#$D4#$C1#$C2#$A6#$CC#$D8#$CE#$C9#$CA' '#$D0#$CF#$D2#$D1#$C4#$CF#$CB'');
  Check((R.Hits[0].Score = R.Hits[1].Score) and
    (R.Hits[1].Score = R.Hits[2].Score + 1),
    #$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$CF#$D0#$D5#$D3#$CB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D2#$A6#$D7#$CE#$CF' '#$CE#$C1' '#$CF#$C4#$C9#$CE' '#$C2#$C1#$CC' '#$D5' '#$D3#$D0#$A6#$CC#$D8#$CE#$CF#$CD#$D5' '#$D2#$C1#$CE#$D6#$D5#$D7#$C1#$CE#$CE#$A6'');

  { 3. Результат можна безпечно розкрити без доступу до mutable registry. }
  Check(AppSearchActionInfo(R.Hits[0], ProgramName, FoundSpec, CommandId),
    #$DA#$CE#$C1#$CA#$C4#$C5#$CE#$C9#$CA' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$A6#$CE#$C6#$CF#$D2#$CD#$C1#$C3#$A6#$C0' '#$D0#$D2#$CF' '#$C4#$A6#$C0'');
  Check((ProgramName = 'System') and (FoundSpec.Identifier = 'system.copy') and
    (FoundSpec.Caption = #$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'') and (CommandId = 42),
    #$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$CE#$C1#$DA#$D7#$D5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9', '#$D0#$A6#$C4#$D0#$C9#$D3' '#$A6' '#$D7#$C9#$CB#$CF#$CE#$D5#$D7#$C1#$CE#$D5' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5'');

  { Пошук за ╕дентиф╕катором проходить той самий глобальний маршрут. }
  R := AppSearchActions('system.copy');
  Check((R.Count = 1) and (R.Hits[0].App = C),
    #$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$CF#$A7' AppAdopt-'#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'');

  R := AppSearchActions(#$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'');
  Check(AppSearchActionInfo(R.Hits[2], ProgramName, FoundSpec, CommandId),
    #$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C9#$CA' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$D4#$C5#$D6' '#$D2#$CF#$DA#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1'');
  Check((ProgramName = #$E4#$D2#$D5#$C7#$C1'') and (FoundSpec.Availability = aaDisabled) and
    (FoundSpec.DisabledReason = #$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$CF' '#$D7' '#$C3#$A6#$CA' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6'') and (CommandId >= 0),
    'UI '#$CF#$C4#$C5#$D2#$D6#$D5#$A4' '#$D4#$CF#$DE#$CE#$D5' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$CF#$D3#$D4#$A6', '#$CE#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$C0#$DE#$C9' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5'');

  { 4. Ун╕кальна д╕я знаходиться одна. }
  R := AppSearchActions(#$F7#$D3#$D4#$C1#$D7#$C9#$D4#$C9'');
  Check(R.Count = 1, '"'#$F7#$D3#$D4#$C1#$D7#$C9#$D4#$C9'" -> '#$CF#$C4#$CE#$C1' '#$C4#$A6#$D1'');
  Check(R.Hits[0].App = A, #$A6' '#$D3#$C1#$CD#$C5' '#$D7' '#$D0#$C5#$D2#$DB#$A6#$CA' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6'');

  { 5. Нема╓ зб╕гу - н╕чого. }
  R := AppSearchActions(#$CE#$A6#$DE#$CF#$C7#$CF' '#$D4#$C1#$CB#$CF#$C7#$CF'');
  Check(R.Count = 0, #$CE#$C5#$CD#$C1#$A4' '#$DA#$C2#$A6#$C7#$D5' -> '#$CE#$A6#$DE#$CF#$C7#$CF'');

  { Top-64: п╕зн╕ший точний зб╕г ма╓ вит╕снити ранн╕ слабш╕ зб╕ги. }
  D := AppDefine(#$EE#$C1#$D3#$C9#$DE#$C5#$CE#$C1' '#$D0#$C5#$D2#$DB#$C1'', 4, 2, @BlankDraw);
  E := AppDefine(#$EE#$C1#$D3#$C9#$DE#$C5#$CE#$C1' '#$C4#$D2#$D5#$C7#$C1'', 4, 2, @BlankDraw);
  F := AppDefine(#$F4#$CF#$DE#$CE#$C9#$CA' '#$DA#$C2#$A6#$C7'', 4, 2, @BlankDraw);
  Check((D >= 0) and (E >= 0) and (F >= 0),
    #$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$C4#$CC#$D1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$CD#$A6#$D3#$D4#$CB#$CF#$D3#$D4#$A6' '#$D0#$CF#$DB#$D5#$CB#$D5' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'');
  for I := 1 to 16 do
  begin
    Check(AppAction(D, 'bulk.d.a' + IntToStr(I), #$F0#$C5#$D2#$DB#$C5'', #$EB#$CF#$CD#$C1#$CE#$C4#$C1' find action', '', @NoOp),
      #$D0#$C5#$D2#$DB#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1': '#$C7#$D2#$D5#$D0#$C1' A ' + IntToStr(I));
    Check(AppAction(D, 'bulk.d.b' + IntToStr(I), #$E4#$D2#$D5#$C7#$C5'', #$EB#$CF#$CD#$C1#$CE#$C4#$C1' find action', '', @NoOp),
      #$D0#$C5#$D2#$DB#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1': '#$C7#$D2#$D5#$D0#$C1' B ' + IntToStr(I));
    Check(AppAction(E, 'bulk.e.a' + IntToStr(I), #$F0#$C5#$D2#$DB#$C5'', #$EB#$CF#$CD#$C1#$CE#$C4#$C1' find action', '', @NoOp),
      #$C4#$D2#$D5#$C7#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1': '#$C7#$D2#$D5#$D0#$C1' A ' + IntToStr(I));
    Check(AppAction(E, 'bulk.e.b' + IntToStr(I), #$E4#$D2#$D5#$C7#$C5'', #$EB#$CF#$CD#$C1#$CE#$C4#$C1' find action', '', @NoOp),
      #$C4#$D2#$D5#$C7#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1': '#$C7#$D2#$D5#$D0#$C1' B ' + IntToStr(I));
  end;
  Check(AppAction(F, 'best.find', #$E6#$C1#$CA#$CC'', 'find', '', @NoOp),
    #$D0#$A6#$DA#$CE#$A6#$CA' '#$D4#$CF#$DE#$CE#$C9#$CA' '#$DA#$C2#$A6#$C7' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF'');
  R := AppSearchActions('find');
  Check(R.Count = AppSearchMax, #$C7#$CC#$CF#$C2#$C1#$CC#$D8#$CE#$C9#$CA' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$C9#$CA' top-64');
  Check((R.Hits[0].App = F) and (R.Hits[0].Score = 12),
    #$D4#$CF#$DE#$CE#$C9#$CA' '#$DA#$C2#$A6#$C7' '#$DA' '#$CF#$D3#$D4#$C1#$CE#$CE#$D8#$CF#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$D7#$C9#$D4#$A6#$D3#$CE#$D1#$A4' '#$D3#$CC#$C1#$C2#$DB#$A6' '#$D2#$C1#$CE#$CE#$A6' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4#$C9'');

  WriteLn('vy_app_search selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
