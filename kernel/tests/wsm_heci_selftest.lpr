{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Протокол HECI проти підставного ME. Відповідь на запит версії взята байт у байт
  із живої плати власника (wsm-os, MEI-COMMUNICATION-MAP.md): 11.8.50.3425. }
program wsm_heci_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  wsm.heci;

type
  TFake = record
    HostCsr, MeCsr: LongWord;
    Sent: array[0..7] of LongWord;
    SentCount: Integer;
    Answer: array[0..7] of LongWord;
    AnswerCount, AnswerRead: Integer;
    Ready, Silent: Boolean;
    Expect: Integer;           { скільки слів запиту чекає підставний ME }
    Resets: Integer;
  end;
  PFake = ^TFake;

var
  Checks, Failed: LongInt;

procedure Check(Ok: Boolean; const What: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failed);
    WriteLn('ПРОВАЛ: ', What);
  end;
end;

function FakeRead(Context: Pointer; Offset: LongWord): LongWord;
var
  F: PFake;
begin
  F := PFake(Context);
  Result := 0;
  case Offset of
    WsmHeciRegHostCsr: Result := F^.HostCsr;
    WsmHeciRegMeCsr:
      begin
        if F^.Ready then
          Result := WsmHeciCsrReady;
        { вказівник запису ME у бітах 16..23, читання в 8..15 }
        if (F^.SentCount = F^.Expect) and not F^.Silent then
          Result := Result or (LongWord(F^.AnswerCount) shl 16) or (LongWord(F^.AnswerRead) shl 8);
      end;
    WsmHeciRegMeWindow:
      begin
        Result := F^.Answer[F^.AnswerRead];
        Inc(F^.AnswerRead);
      end;
  end;
end;

procedure FakeWrite(Context: Pointer; Offset, Value: LongWord);
var
  F: PFake;
begin
  F := PFake(Context);
  case Offset of
    WsmHeciRegHostWindow:
      begin
        F^.Sent[F^.SentCount] := Value;
        Inc(F^.SentCount);
      end;
    WsmHeciRegHostCsr:
      begin
        if (Value and WsmHeciCsrReset) <> 0 then
          Inc(F^.Resets);
        { глибина буфера 32 слоти, як на платі }
        F^.HostCsr := (Value and $FF) or (LongWord(32) shl 24);
      end;
  end;
end;

procedure FakePause(Context: Pointer);
begin
end;

procedure Start(out F: TFake; out Io: TWsmHeciIo);
const
  Owner: array[0..7] of LongWord = (
    $801C0007,                               { заголовок: 28 байтів від клієнта 7 }
    $000082FF, $000B0008, $00320D61, $000B0008, $00320D61, $000B0008, $00320D61);
var
  I: Integer;
begin
  FillChar(F, SizeOf(F), 0);
  F.Ready := True;
  F.Expect := 2;
  F.HostCsr := LongWord(32) shl 24;
  F.AnswerCount := 8;
  for I := 0 to 7 do
    F.Answer[I] := Owner[I];
  Io.Context := @F;
  Io.Read := @FakeRead;
  Io.Write := @FakeWrite;
  Io.Pause := @FakePause;
  Io.Polls := 8;
end;

{ Відповідь ME на один запит: Words слів із платні власника. }
procedure Answer(out F: TFake; out Io: TWsmHeciIo; Expect: Integer; const Words: array of LongWord);
var
  I: Integer;
begin
  Start(F, Io);
  F.Expect := Expect;
  F.AnswerCount := Length(Words);
  for I := 0 to High(Words) do
    F.Answer[I] := Words[I];
end;

var
  Sku: LongWord;
  Flash: Byte;
  F: TFake;
  Io: TWsmHeciIo;
  V: TWsmMeVersion;
  S: TWsmMeState;
begin
  Start(F, Io);
  Check(WsmHeciFirmwareVersion(Io, V) = heciOk, 'відповідь прийнято');
  Check((V.Major = 11) and (V.Minor = 8) and (V.Hotfix = 50) and (V.Build = 3425), 'версія 11.8.50.3425');
  Check((F.SentCount = 2) and (F.Sent[0] = $80040007) and (F.Sent[1] = $000002FF),
    'надіслано лише запит версії');
  Check(F.Resets = 1, 'одне скидання інтерфейсу');

  Start(F, Io);
  F.Ready := False;
  Check(WsmHeciFirmwareVersion(Io, V) = heciNotReady, 'ME не готовий');
  Check(F.SentCount = 0, 'неготовому ME нічого не шлемо');

  Start(F, Io);
  F.Silent := True;
  Check(WsmHeciFirmwareVersion(Io, V) = heciNoAnswer, 'мовчання ME не підвішує');

  Start(F, Io);
  F.Answer[1] := $050082FF;
  Check(WsmHeciFirmwareVersion(Io, V) = heciBadAnswer, 'код помилки MKHI відхилено');
  Check(V.Major = 0, 'після відмови версії нема');

  Start(F, Io);
  F.Answer[0] := $81FF0007;
  Check(WsmHeciFirmwareVersion(Io, V) = heciBadAnswer, 'задовгу відповідь відхилено');

  Start(F, Io);
  F.Answer[0] := $801C0020;
  Check(WsmHeciFirmwareVersion(Io, V) = heciBadAnswer, 'чужого клієнта відхилено');

  S := WsmHeciState($00000255);
  Check((S.WorkingState = 5) and S.ManufacturingMode and (S.OperationMode = 0), 'HFSTS1: режим виробництва');
  S := WsmHeciState($00030245);
  Check((not S.ManufacturingMode) and (S.OperationMode = 3), 'HFSTS1: тимчасово вимкнено');

  { fwcaps: 03820000 00000000 04 40111031 }
  Answer(F, Io, 3, [$800D0007, $00008203, $00000000, $10114004, $00000031]);
  Check((WsmHeciSku(Io, Sku) = heciOk) and (Sku = $31101140), 'прапорці прошивки з плати');
  Check((F.Sent[0] = $80080007) and (F.Sent[1] = $00000203) and (F.Sent[2] = 0), 'запит прапорців');
  Check(F.Resets = 0, 'без нового скидання');
  Check(not WsmHeciManageability($31101140) and WsmHeciManageability($00000004), 'біт віддаленого керування');
  { hmrfpo-status: 05830000 02000000 }
  Answer(F, Io, 2, [$80080007, $00008305, $00000002]);
  Check((WsmHeciFlashAccess(Io, Flash) = heciOk) and (Flash = 2), 'доступ до прошивки відкрито');
  Check((F.Sent[0] = $80040007) and (F.Sent[1] = $00000305), 'запит лише стану, не вмикання');
  Answer(F, Io, 2, [$80080007, $05008305, $00000000]);
  Check(WsmHeciFlashAccess(Io, Flash) = heciBadAnswer, 'помилку MKHI не видаємо за стан');
  Answer(F, Io, 3, [$80040007, $00008203]);
  Check(WsmHeciSku(Io, Sku) = heciBadAnswer, 'обрізану відповідь відхилено');

  if Failed <> 0 then
  begin
    WriteLn('HECI: провалів ', Failed, ' з ', Checks);
    Halt(1);
  end;
  WriteLn('HECI=PASS checks=', Checks);
end.
