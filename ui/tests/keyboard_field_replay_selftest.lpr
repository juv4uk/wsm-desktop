{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Standalone keyboard-to-field integration self-test for #948.
  Drives the same event path as journal replay without modifying the shared
  vyshnia_m0.lpr self-test source.
}
program keyboard_field_replay_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_region, vy_frame, vy_wm, vy_replay, vy_ctrl, vy_layout, vy_input, vy_events, vy_wm_paint, vy_wm_core;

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
  LinuxPhysicalKeyMapMatches := Length(UsKeys) = High(LinuxLetterCodes) + 1;
  if not LinuxPhysicalKeyMapMatches then
    Exit;
  for I := Low(LinuxLetterCodes) to High(LinuxLetterCodes) do
    if LinuxKeyToKey(LinuxLetterCodes[I]) <> Ord(UsKeys[I + 1]) then
      Exit(False);
end;

function SameFrames(const A, B: TFrame): Boolean;
var
  I: LongInt;
begin
  SameFrames := (A.Width = B.Width) and (A.Height = B.Height) and
    (Length(A.Bits) = Length(B.Bits));
  if SameFrames then
    for I := 0 to High(A.Bits) do
      if A.Bits[I] <> B.Bits[I] then
        Exit(False);
end;

function ReplayKeyboardSession(var WordText, PairText, PunctuationText, FullText,
  LowerText, UpperText: string; var PairCaretAfterBackspace, PairCaret: LongInt;
  var Final: TFrame): Boolean;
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
  ReplayKeyboardSession := False;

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
  ReplayKeyboardSession := LayoutCur = LayoutUk;
end;

procedure ModifierStateSelfTest;
var
  Input: TInput;
  ModsBefore, ActionKey: LongInt;
begin
  FillChar(Input, SizeOf(Input), 0);

  { A press on fd 0 must survive an unmatched release from fd 1. }
  LinuxModifierUpdate(Input, 0, 42, True);
  LinuxModifierUpdate(Input, 1, 42, False);
  Check('fd B unmatched Shift release cannot clear fd A held Shift',
    (Input.Mods = modShift) and ((Input.ModifierDown[0] and $01) <> 0) and
    (Input.ModifierDown[1] = 0));

  { Same physical key on two fds is represented by two independent bits. }
  LinuxModifierUpdate(Input, 1, 42, True);
  LinuxModifierUpdate(Input, 0, 42, False);
  Check('fd A Shift release leaves fd B Shift active',
    (Input.Mods = modShift) and (Input.ModifierDown[0] = 0) and
    ((Input.ModifierDown[1] and $01) <> 0));
  LinuxModifierUpdate(Input, 1, 42, False);
  Check('aggregate Shift clears after the last device releases it', Input.Mods = 0);

  { Left and right sides also remain independent across fds. }
  LinuxModifierUpdate(Input, 0, 42, True);
  LinuxModifierUpdate(Input, 1, 54, True);
  LinuxModifierUpdate(Input, 0, 42, False);
  Check('releasing fd A left Shift keeps fd B right Shift active',
    (Input.Mods = modShift) and (Input.ModifierDown[0] = 0) and
    ((Input.ModifierDown[1] and $02) <> 0));
  LinuxModifierUpdate(Input, 1, 54, False);
  Check('both Shift sides released clears aggregate state', Input.Mods = 0);

  { EVIOCGKEY snapshot/resync replaces one fd only. }
  LinuxModifierSetDevice(Input, 0, $01);
  LinuxModifierSetDevice(Input, 1, $10);
  Check('device snapshots combine Shift from A and Alt from B',
    Input.Mods = (modShift or modAlt));
  LinuxModifierSetDevice(Input, 1, 0);
  Check('resync of fd B clears only fd B and preserves fd A Shift',
    (Input.Mods = modShift) and (Input.ModifierDown[0] = $01));
  LinuxModifierSetDevice(Input, 0, 0);
  Check('resync release of final device clears aggregate modifiers', Input.Mods = 0);

  { Ctrl and Alt must use the same per-fd ownership rules. }
  LinuxModifierUpdate(Input, 0, 29, True);
  LinuxModifierUpdate(Input, 1, 29, False);
  Check('fd B unmatched Ctrl release cannot clear fd A Ctrl', Input.Mods = modCtrl);
  LinuxModifierUpdate(Input, 1, 29, True);
  LinuxModifierUpdate(Input, 0, 29, False);
  Check('fd B Ctrl remains after fd A releases its own Ctrl', Input.Mods = modCtrl);
  LinuxModifierUpdate(Input, 1, 29, False);
  Check('Ctrl clears after last fd release', Input.Mods = 0);

  LinuxModifierUpdate(Input, 0, 56, True);
  LinuxModifierUpdate(Input, 1, 100, True);
  LinuxModifierUpdate(Input, 0, 56, False);
  Check('releasing fd A left Alt keeps fd B right Alt active', Input.Mods = modAlt);
  LinuxModifierUpdate(Input, 1, 100, False);
  Check('Alt clears after both devices release', Input.Mods = 0);

  { Super activation is delayed until all devices/sides have released it. }
  LinuxModifierUpdate(Input, 0, 125, True);
  LinuxModifierUpdate(Input, 1, 126, True);
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 0, 125, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 125, False, False);
  Check('releasing fd A Super does not activate while fd B Super is held',
    (Input.Mods = 8) and (ActionKey = 0));
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 1, 126, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 126, False, False);
  Check('final unused Super release activates exactly once', ActionKey = 290);
  Check('used Super chord remains suppressed',
    LinuxModifierReleaseKey(8, 0, 126, True, False) = 0);

  { Alt+Shift toggles only when the complete combination becomes inactive. }
  FillChar(Input, SizeOf(Input), 0);
  LinuxModifierUpdate(Input, 0, 42, True);
  Input.ChordUsed := True; { a normal key was pressed before Alt completed the pair }
  LinuxModifierUpdate(Input, 1, 56, True);
  Check('a fresh Alt+Shift pair resets the previous chord-used state', not Input.ChordUsed);
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 1, 56, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 56, False, Input.ChordUsed);
  Check('unused Alt+Shift toggles on final release across devices', ActionKey = 291);

  FillChar(Input, SizeOf(Input), 0);
  LinuxModifierUpdate(Input, 0, 42, True);
  LinuxModifierUpdate(Input, 1, 56, True);
  Input.ChordUsed := True; { an ordinary key was pressed while Alt+Shift was held }
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 1, 56, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 56, False, Input.ChordUsed);
  Check('Alt+Shift used by a normal key does not toggle layout', ActionKey = 0);

  FillChar(Input, SizeOf(Input), 0); { попередній сценарій лишив Shift утриманим на пристрої 0 }
  Check('unknown Linux modifier code leaves all device masks unchanged',
    (LinuxModifierUpdate(Input, 0, 999, True) = Input.Mods) and
    (Input.ModifierDown[0] = 0) and (Input.ModifierDown[1] = 0));

  { Lost history on one fd suppresses chords even while another fd keeps them active. }
  FillChar(Input, SizeOf(Input), 0);
  LinuxModifierSetDevice(Input, 0, $01); { left Shift on fd A }
  LinuxModifierSetDevice(Input, 1, $10); { left Alt on fd B }
  LinuxModifierHistoryLost(Input);
  Check('lost fd history marks distributed Alt+Shift chord used while still active',
    (Input.Mods = (modAlt or modShift)) and Input.ChordUsed);
  ModsBefore := Input.Mods;
  LinuxModifierSetDevice(Input, 1, 0);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 56, False, Input.ChordUsed);
  Check('final Alt release after other-fd history loss cannot synthesize layout toggle',
    ActionKey = 0);

  FillChar(Input, SizeOf(Input), 0);
  LinuxModifierSetDevice(Input, 0, $40); { left Super on fd A }
  LinuxModifierSetDevice(Input, 1, $80); { right Super on fd B }
  LinuxModifierHistoryLost(Input);
  Check('lost fd history marks Super used while another fd still holds Super',
    (Input.Mods = 8) and Input.SuperUsed);
  ModsBefore := Input.Mods;
  LinuxModifierSetDevice(Input, 0, 0);
  LinuxModifierSetDevice(Input, 1, 0);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 126, Input.SuperUsed, False);
  Check('final Super release after history loss cannot synthesize Super action',
    ActionKey = 0);

  FillChar(Input, SizeOf(Input), 0);
  LinuxModifierHistoryLost(Input);
  Check('history loss without active modifiers does not mark actions used',
    (not Input.ChordUsed) and (not Input.SuperUsed));

  { A fresh Super press after the lost chord must be usable again. }
  FillChar(Input, SizeOf(Input), 0);
  LinuxModifierSetDevice(Input, 0, $40);
  LinuxModifierHistoryLost(Input);
  LinuxModifierSetDevice(Input, 0, 0);
  LinuxModifierUpdate(Input, 0, 125, True);
  Check('fresh Super press clears history-loss suppression after old chord ends',
    (Input.Mods = 8) and (not Input.SuperUsed));
  ModsBefore := Input.Mods;
  LinuxModifierUpdate(Input, 0, 125, False);
  ActionKey := LinuxModifierReleaseKey(ModsBefore, Input.Mods, 125,
    Input.SuperUsed, Input.ChordUsed);
  Check('fresh unused Super chord still activates after history loss', ActionKey = 290);
end;

var
  WordA, PairA, PunctuationA, FullA, LowerA, UpperA: string;
  WordB, PairB, PunctuationB, FullB, LowerB, UpperB: string;
  CaretAfterBackspaceA, CaretAfterBackspaceB, CaretA, CaretB: LongInt;
  FrameA, FrameB: TFrame;
  RunA, RunB: Boolean;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
  { Джерело й буфер тепер у UTF-8: літера а - два байти, тому межа
    каретки після неї - 2. Після міграції 2026-12-21 дерево знову UTF-8,
    і очікування 1 байт лишилося від KOI8-U-періоду. }
  Check('Left/Backspace removes whole ї and leaves the caret at byte boundary 0',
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
