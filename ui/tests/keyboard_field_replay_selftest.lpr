{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Standalone keyboard-to-field integration self-test for #948.
  Drives the same event path as journal replay without modifying the shared
  vyshnia_m0.lpr self-test source.
}
program keyboard_field_replay_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_frame, vy_wm, vy_replay, vy_ctrl, vy_layout;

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

function ReplayKeyboardSession(out WordText, PairText, PunctuationText, FullText: string;
  out PairCaret: LongInt; out Final: TFrame): Boolean;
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
  PX, PY, I: LongInt;
  FWord, FPair, FPunctuation, FFull: LongInt;
  Err: string;
begin
  WordText := '';
  PairText := '';
  PunctuationText := '';
  FullText := '';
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
  if (FWord <> 0) or (FPair <> 1) or (FPunctuation <> 2) or (FFull <> 3) then
    Exit;
  if not WmAddDialog(Wm, 18, 20, 194, 76, @Dlg, 'Keyboard test', 0) then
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
  end;

  WordText := DlgFieldText(Dlg, FWord);
  PairText := DlgFieldText(Dlg, FPair);
  PunctuationText := DlgFieldText(Dlg, FPunctuation);
  FullText := DlgFieldText(Dlg, FFull);
  PairCaret := Dlg.Ctl[FPair].Caret;
  Result := LayoutCur = LayoutUk;
end;

var
  WordA, PairA, PunctuationA, FullA: string;
  WordB, PairB, PunctuationB, FullB: string;
  CaretA, CaretB: LongInt;
  FrameA, FrameB: TFrame;
  RunA, RunB: Boolean;

begin
  RunA := ReplayKeyboardSession(WordA, PairA, PunctuationA, FullA, CaretA, FrameA);
  RunB := ReplayKeyboardSession(WordB, PairB, PunctuationB, FullB, CaretB, FrameB);

  Check('UKR physical keys produce українська', RunA and (WordA = 'українська'));
  Check('UTF-8 Left/Backspace removes one whole ї and keeps caret aligned',
    RunA and (PairA = 'а') and (CaretA = 2));
  Check('Shift and UKR punctuation produce Ї apostrophe dot comma',
    RunA and (PunctuationA = 'Ї''.,'));
  Check('60-byte field rejects another two-byte character without mutation',
    RunA and (Length(FullA) = 60) and (FullA = StringOfChar('x', 60)));
  Check('same event journal replay yields identical fields, caret and frame',
    RunA and RunB and (WordA = WordB) and (PairA = PairB) and
    (PunctuationA = PunctuationB) and (FullA = FullB) and
    (CaretA = CaretB) and SameFrames(FrameA, FrameB));

  if Failures > 0 then
  begin
    WriteLn(Failures, ' keyboard replay checks failed');
    Halt(1);
  end;
  WriteLn('all keyboard field replay checks passed');
end.
