{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Standalone keyboard-to-field integration self-test for #948.
  Drives the same event path as journal replay without modifying the shared
  vyshnia_m0.lpr self-test source.
}
program keyboard_field_replay_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_frame, vy_wm, vy_replay, vy_ctrl, vy_layout, vy_input, vy_events;

const
  UsKeys = 'qwertyuiopasdfghjklzxcvbnm';
  UkLowerByPhysicalKey = 'йцукенгшщзфівапролдячсмить';
  UkUpperByPhysicalKey = 'ЙЦУКЕНГШЩЗФІВАПРОЛДЯЧСМИТЬ';
  LinuxLetterCodes: array[0..25] of LongInt = (
    16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
    30, 31, 32, 33, 34, 35, 36, 37, 38,
    44, 45, 46, 47, 48, 49, 50
  );

var
  Failures: LongInt = 0;

procedure Check(const Name: string; Cond: Boolean);
begin
  if Cond then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

function LinuxPhysicalKeyMapMatches: Boolean;
var
  I: LongInt;
begin
  Result := Length(UsKeys) = High(LinuxLetterCodes) + 1;
  if not Result then
    Exit;
  for I := Low(LinuxLetterCodes) to High(LinuxLetterCodes) do
    if LinuxKeyToKey(LinuxLetterCodes[I]) <> Ord(UsKeys[I + 1]) then
      Exit(False);
end;

function SameFrames(const A, B: TFrame): Boolean;
var
  I: LongInt;
begin
  Result := (A.Width = B.Width) and (A.Height = B.Height) and
    (Length(A.Bits) = Length(B.Bits));
  if Result then
    for I := 0 to High(A.Bits) do
      if A.Bits[I] <> B.Bits[I] then
        Exit(False);
end;

function ReplayKeyboardSession(out WordText, PairText, PunctuationText, FullText,
  LowerText, UpperText: string; out PairCaretAfterBackspace, PairCaret: LongInt;
  out Final: TFrame): Boolean;
const
  Script: array[0..23] of string = (
    'k layout',
    'k e', 'k r', 'k h', 'k f', 'k rbracket', 'k y', 'k c', 'k m', 'k r', 'k f',
    'k tab',
    'k rbracket', 'k f', 'k left', 'k backspace', 'k right',
    'k tab',
    'k shift+rbracket', 'k grave', 'k slash', 'k shift+slash',
    'k tab',
    'k q'
  );
var
  Wm: TWm;
  Dlg: TDialog;
  PX, PY, I, J: LongInt;
  FWord, FPair, FPunctuation, FFull, FLower, FUpper: LongInt;
  KeyLine, Err: string;
begin
  WordText := '';
  PairText := '';
  PunctuationText := '';
  FullText := '';
  LowerText := '';
  UpperText := '';
  PairCaretAfterBackspace := -1;
  PairCaret := -1;
  Result := False;

  { The journal records the layout toggle; each replay starts at documented ENG. }
  LayoutCur := LayoutUs;
  WmInit(Wm, 240, 160);
  DlgInit(Dlg);
  FWord := DlgField(Dlg, 6, 4, 184, '');
  FPair := DlgField(Dlg, 6, 22, 184, '');
  FPunctuation := DlgField(Dlg, 6, 40, 184, '');
  FFull := DlgField(Dlg, 6, 58, 184, StringOfChar('x', 60));
  FLower := DlgField(Dlg, 6, 76, 184, '');
  FUpper := DlgField(Dlg, 6, 94, 184, '');
  if (FWord <> 0) or (FPair <> 1) or (FPunctuation <> 2) or
     (FFull <> 3) or (FLower <> 4) or (FUpper <> 5) then
    Exit;
  if not WmAddDialog(Wm, 18, 8, 194, 136, @Dlg, 'Keyboard test', 0) then
    Exit;

  FrameInit(Final, 240, 160);
  WmPaintAll(Wm, Final);
  PX := 0;
  PY := 0;
  for I := Low(Script) to High(Script) do
  begin
    Err := ReplayLine(Wm, Final, PX, PY, Script[I]);
    if Err <> '' then
    begin
      WriteLn('replay error: ', Err, ' (', Script[I], ')');
      Exit;
    end;
    { Capture the byte cursor immediately after Backspace, before Right can normalize it. }
    if I = 15 then
      PairCaretAfterBackspace := Dlg.Ctl[FPair].Caret;
  end;

  { Traverse all 26 physical letter keys in both cases through the same event path. }
  Err := ReplayLine(Wm, Final, PX, PY, 'k tab');
  if Err <> '' then begin WriteLn('replay error: ', Err); Exit; end;
  for J := 1 to Length(UsKeys) do
  begin
    KeyLine := 'k ' + Copy(UsKeys, J, 1);
    Err := ReplayLine(Wm, Final, PX, PY, KeyLine);
    if Err <> '' then begin WriteLn('replay error: ', Err, ' (', KeyLine, ')'); Exit; end;
  end;
  Err := ReplayLine(Wm, Final, PX, PY, 'k tab');
  if Err <> '' then begin WriteLn('replay error: ', Err); Exit; end;
  for J := 1 to Length(UsKeys) do
  begin
    KeyLine := 'k shift+' + Copy(UsKeys, J, 1);
    Err := ReplayLine(Wm, Final, PX, PY, KeyLine);
    if Err <> '' then begin WriteLn('replay error: ', Err, ' (', KeyLine, ')'); Exit; end;
  end;

  WordText := DlgFieldText(Dlg, FWord);
  PairText := DlgFieldText(Dlg, FPair);
  PunctuationText := DlgFieldText(Dlg, FPunctuation);
  FullText := DlgFieldText(Dlg, FFull);
  LowerText := DlgFieldText(Dlg, FLower);
  UpperText := DlgFieldText(Dlg, FUpper);
  PairCaret := Dlg.Ctl[FPair].Caret;
  Result := LayoutCur = LayoutUk;
end;

procedure ModifierStateSelfTest;
var
  Input: TInput;
  ModsBefore, ActionKey, I: LongInt;
  RefsBefore: array[0..7] of Byte;
begin
  FillChar(Input, SizeOf(Input), 0);

  LinuxModifierUpdate(Input, 42, True);
  LinuxModifierUpdate(Input, 54, True);
  LinuxModifierUpdate(Input, 42, False);
  Check('releasing left Shift keeps right Shift active',
    (Input.Mods = modShift) and (Input.ModifierRefs[1] = 1));
  LinuxModifierUpdate(Input, 54, False);
  Check('Shift clears only after both sides are released', Input.Mods = 0);

  LinuxModifierUpdate(Input, 42, True);
  LinuxModifierUpdate(Input, 42, True);
  Check('same-side Shift presses from two devices are reference-counted',
    (Input.Mods = modShift) and (Input.ModifierRefs[0] = 2));
  LinuxModifierUpdate(Input, 42, False);
  Check('one device releasing Shift does not clear the other device',
    (Input.Mods = modShift) and (Input.ModifierRefs[0] = 1));
  LinuxModifierUpdate(Input, 42, False);
  LinuxModifierUpdate(Input, 42, False);
  Check('last Shift release clears the bit and extra release cannot underflow',
    (Input.Mods = 0) and (Input.ModifierRefs[0] = 0));

  LinuxModifierUpdate(Input, 29, True);
  LinuxModifierUpdate(Input, 29, True);
  Check('same-side Ctrl presses from two devices are reference-counted',
    (Input.Mods = modCtrl) and (Input.ModifierRefs[2] = 2));
  LinuxModifierUpdate(Input, 29, False);
  Check('one device releasing Ctrl does not clear the other device',
    (Input.Mods = modCtrl) and (Input.ModifierRefs[2] = 1));
  LinuxModifierUpdate(Input, 29, False);
  Check('last same-side Ctrl release clears the modifier bit',
    (Input.Mods = 0) and (Input.ModifierRefs[2] = 0));
  LinuxModifierUpdate(Input, 97, True);
  LinuxModifierUpdate(Input, 29, False);
  Check('releasing left Ctrl keeps right Ctrl active', Input.Mods = modCtrl);
  LinuxModifierUpdate(Input, 97, False);
  Check('Ctrl clears after both sides are released', Input.Mods = 0);

  LinuxModifierUpdate(Input, 56, True);
  LinuxModifierUpdate(Input, 100, True);
  LinuxModifierUpdate(Input, 56, False);
  Check('releasing left Alt keeps right Alt active', Input.Mods = modAlt);
  LinuxModifierUpdate(Input, 100, False);
  Check('Alt clears after both sides are released', Input.Mods = 0);

  LinuxModifierUpdate(Input, 125, True);
  LinuxModifierUpdate(Input, 125, True);
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 125, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 125, False, False);
  Check('one of two same-side Super presses releasing leaves Super active',
    (Input.Mods = 8) and (Input.ModifierRefs[6] = 1) and (ActionKey = 0));
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 125, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 125, False, False);
  Check('final same-side Super release activates exactly once', ActionKey = 290);

  LinuxModifierUpdate(Input, 125, True);
  LinuxModifierUpdate(Input, 126, True);
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 125, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 125, False, False);
  Check('releasing one Super side does not activate Super while the other is held',
    (Input.Mods = 8) and (ActionKey = 0));
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 126, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 126, False, False);
  Check('the final unused Super release activates exactly once', ActionKey = 290);
  Check('used Super chord does not activate on final release',
    LinuxModifierReleaseKey(8, 0, 125, True, False) = 0);

  LinuxModifierUpdate(Input, 42, True);
  LinuxModifierUpdate(Input, 54, True);
  LinuxModifierUpdate(Input, 56, True);
  LinuxModifierUpdate(Input, 56, True);
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 42, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 42, False, False);
  Check('releasing one Shift side does not finish Alt+Shift while other Shift is held',
    (Input.Mods = (modShift or modAlt)) and (ActionKey = 0));
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 56, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 56, False, False);
  Check('one of two Alt presses releasing does not finish Alt+Shift',
    (Input.Mods = (modShift or modAlt)) and (Input.ModifierRefs[4] = 1) and (ActionKey = 0));
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 56, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 56, False, False);
  Check('Alt+Shift toggles only after the final Alt press is released',
    (Input.Mods = modShift) and (ActionKey = 291));
  Check('a used Alt+Shift chord does not toggle layout',
    LinuxModifierReleaseKey(5, 1, 56, False, True) = 0);

  FillChar(Input, SizeOf(Input), 0);
  LinuxModifierUpdate(Input, 42, True);
  Input.ChordUsed := True;  { a normal key was pressed while Shift alone was held }
  LinuxModifierUpdate(Input, 56, True);
  Check('a newly completed Alt+Shift chord resets the old used state', not Input.ChordUsed);
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 56, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 56, False, Input.ChordUsed);
  Check('the new unused Alt+Shift chord toggles on final release', ActionKey = 291);

  ModsBefore := Input.Mods;
  for I := Low(RefsBefore) to High(RefsBefore) do
    RefsBefore[I] := Input.ModifierRefs[I];
  Check('unknown Linux modifier code leaves all modifier state unchanged',
    (LinuxModifierUpdate(Input, 999, True) = ModsBefore) and
    (Input.Mods = ModsBefore) and
    (Input.ModifierRefs[0] = RefsBefore[0]) and
    (Input.ModifierRefs[1] = RefsBefore[1]) and
    (Input.ModifierRefs[2] = RefsBefore[2]) and
    (Input.ModifierRefs[3] = RefsBefore[3]) and
    (Input.ModifierRefs[4] = RefsBefore[4]) and
    (Input.ModifierRefs[5] = RefsBefore[5]) and
    (Input.ModifierRefs[6] = RefsBefore[6]) and
    (Input.ModifierRefs[7] = RefsBefore[7]));
end;

var
  WordA, PairA, PunctuationA, FullA, LowerA, UpperA: string;
  WordB, PairB, PunctuationB, FullB, LowerB, UpperB: string;
  CaretAfterBackspaceA, CaretAfterBackspaceB, CaretA, CaretB: LongInt;
  FrameA, FrameB: TFrame;
  RunA, RunB: Boolean;

begin
  ModifierStateSelfTest;
  Check('Linux evdev QWERTY letter codes map to all 26 physical key IDs', LinuxPhysicalKeyMapMatches);
  Check('Linux left/right Shift and Alt codes map to the expected modifiers',
    (LinuxModifier(42) = modShift) and (LinuxModifier(54) = modShift) and
    (LinuxModifier(56) = modAlt) and (LinuxModifier(100) = modAlt));

  RunA := ReplayKeyboardSession(WordA, PairA, PunctuationA, FullA, LowerA, UpperA,
    CaretAfterBackspaceA, CaretA, FrameA);
  RunB := ReplayKeyboardSession(WordB, PairB, PunctuationB, FullB, LowerB, UpperB,
    CaretAfterBackspaceB, CaretB, FrameB);

  Check('UKR physical keys produce українська', RunA and (WordA = 'українська'));
  Check('UTF-8 Left/Backspace removes whole ї and leaves the caret at byte boundary 0',
    RunA and (PairA = 'а') and (CaretAfterBackspaceA = 0));
  Check('Right moves the caret over the remaining two-byte а to byte end 2',
    RunA and (CaretA = 2));
  Check('Shift and UKR punctuation produce Ї apostrophe dot comma',
    RunA and (PunctuationA = 'Ї''.,'));
  Check('60-byte field rejects another two-byte character without mutation',
    RunA and (Length(FullA) = 60) and (FullA = StringOfChar('x', 60)));
  Check('all 26 physical letter keys produce the full Ukrainian lowercase row set',
    RunA and (LowerA = UkLowerByPhysicalKey));
  Check('Shift + all 26 physical letter keys produce the full Ukrainian uppercase row set',
    RunA and (UpperA = UkUpperByPhysicalKey));
  Check('same event journal replay yields identical fields, caret and frame',
    RunA and RunB and (WordA = WordB) and (PairA = PairB) and
    (PunctuationA = PunctuationB) and (FullA = FullB) and
    (LowerA = LowerB) and (UpperA = UpperB) and
    (CaretAfterBackspaceA = CaretAfterBackspaceB) and
    (CaretA = CaretB) and SameFrames(FrameA, FrameB));

  if Failures > 0 then
  begin
    WriteLn(Failures, ' keyboard replay checks failed');
    Halt(1);
  end;
  WriteLn('all keyboard field replay checks passed');
end.
