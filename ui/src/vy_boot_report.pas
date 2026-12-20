{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Що робити, коли крок завантаження не вдався.

  Модуль в╕дпов╕да╓ на одне питання: продовжувати, сказати в serial ╕
  продовжити, чи зупинитись. Н╕чого не малю╓ й не ч╕па╓ зал╕за - лише
  р╕шення, щоб його можна було перев╕рити без QEMU.

  Правило просте: мовчазна в╕дмова заборонена. Кожен зб╕й або
  зупиня╓ завантаження, або лиша╓ сл╕д у serial. Тихо "якось
  протягнути" не можна - саме так система й ста╓ пасткою.

  Нав╕що окремий модуль: ADR 0038 ф╕ксу╓, що recovery в ядр╕ нема╓.
  Це перший крок - не recovery, а чесна в╕дмова зам╕сть не╖. }

unit vy_boot_report;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

type
  { Наск╕льки крок важливий для подальшого життя системи. }
  TBootCriticality = (bcEssential, bcDegradable);

  TBootVerdict = (bvContinue, bvWarnAndContinue, bvHalt);

  TBootDecision = record
    Verdict: TBootVerdict;
    { Що написати в serial. Порожн╕й рядок - писати н╕чого. }
    Message: ShortString;
  end;

{ Р╕шення за одним кроком. Stage - коротка назва кроку для пов╕домлення. }
function DecideOnFailure(Stage: ShortString;
  Criticality: TBootCriticality): TBootDecision;

{ Р╕шення за набором: якщо хоч один критичний крок упав - зупинка. }
function DecideOnSummary(EssentialFailed, DegradableFailed: LongInt):
  TBootDecision;

{ Чи ╓ в р╕шенн╕ сл╕д для serial. }
function DecisionHasTrace(const D: TBootDecision): Boolean;

implementation

function DecideOnFailure(Stage: ShortString;
  Criticality: TBootCriticality): TBootDecision;
begin
  Result.Message := '';
  if Criticality = bcEssential then
  begin
    Result.Verdict := bvHalt;
    Result.Message := 'СТОП: ' + Stage;
  end
  else
  begin
    Result.Verdict := bvWarnAndContinue;
    Result.Message := 'увага: ' + Stage;
  end;
end;

function DecideOnSummary(EssentialFailed, DegradableFailed: LongInt):
  TBootDecision;
begin
  Result.Message := '';
  if EssentialFailed > 0 then
  begin
    Result.Verdict := bvHalt;
    Result.Message := 'СТОП: критичних збо╖в ';
    { без Format: у ядр╕ його нема╓, ╕ в╕н же пада╓ на кирилиц╕ }
    if EssentialFailed < 10 then
      Result.Message := Result.Message + Chr(Ord('0') + EssentialFailed)
    else
      Result.Message := Result.Message + '>9';
  end
  else if DegradableFailed > 0 then
  begin
    Result.Verdict := bvWarnAndContinue;
    Result.Message := 'увага: часткових збо╖в';
  end
  else
    Result.Verdict := bvContinue;
end;

function DecisionHasTrace(const D: TBootDecision): Boolean;
begin
  Result := D.Message <> '';
end;

end.
