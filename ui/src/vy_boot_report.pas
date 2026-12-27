{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Що робити, коли крок завантаження не вдався.

  Модуль відповідає на одне питання: продовжувати, сказати в serial і
  продовжити, чи зупинитись. Нічого не малює й не чіпає заліза - лише
  рішення, щоб його можна було перевірити без QEMU.

  Правило просте: мовчазна відмова заборонена. Кожен збій або
  зупиняє завантаження, або лишає слід у serial. Тихо "якось
  протягнути" не можна - саме так система й стає пасткою.

  Навіщо окремий модуль: ADR 0038 фіксує, що recovery в ядрі немає.
  Це перший крок - не recovery, а чесна відмова замість неї. }

unit vy_boot_report;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

type
  { Наскільки крок важливий для подальшого життя системи. }
  TBootCriticality = (bcEssential, bcDegradable);

  TBootVerdict = (bvContinue, bvWarnAndContinue, bvHalt);

  TBootDecision = record
    Verdict: TBootVerdict;
    { Що написати в serial. Порожній рядок - писати нічого. }
    Message: ShortString;
  end;

{ Рішення за одним кроком. Stage - коротка назва кроку для повідомлення. }
function DecideOnFailure(Stage: ShortString;
  Criticality: TBootCriticality): TBootDecision;

{ Рішення за набором: якщо хоч один критичний крок упав - зупинка. }
function DecideOnSummary(EssentialFailed, DegradableFailed: LongInt):
  TBootDecision;

{ Чи є в рішенні слід для serial. }
function DecisionHasTrace(const D: TBootDecision): Boolean;

implementation

function DecideOnFailure(Stage: ShortString;
  Criticality: TBootCriticality): TBootDecision;
begin
  DecideOnFailure.Message := '';
  if Criticality = bcEssential then
  begin
    DecideOnFailure.Verdict := bvHalt;
    DecideOnFailure.Message := 'СТОП: ' + Stage;
  end
  else
  begin
    DecideOnFailure.Verdict := bvWarnAndContinue;
    DecideOnFailure.Message := 'увага: ' + Stage;
  end;
end;

function DecideOnSummary(EssentialFailed, DegradableFailed: LongInt):
  TBootDecision;
begin
  DecideOnSummary.Message := '';
  if EssentialFailed > 0 then
  begin
    DecideOnSummary.Verdict := bvHalt;
    DecideOnSummary.Message := 'СТОП: критичних збоїв ';
    { без Format: у ядрі його немає, і він же падає на кирилиці }
    if EssentialFailed < 10 then
      DecideOnSummary.Message := DecideOnSummary.Message + Chr(Ord('0') + EssentialFailed)
    else
      DecideOnSummary.Message := DecideOnSummary.Message + '>9';
  end
  else if DegradableFailed > 0 then
  begin
    DecideOnSummary.Verdict := bvWarnAndContinue;
    DecideOnSummary.Message := 'увага: часткових збоїв';
  end
  else
    DecideOnSummary.Verdict := bvContinue;
end;

function DecisionHasTrace(const D: TBootDecision): Boolean;
begin
  DecisionHasTrace := D.Message <> '';
end;

end.
