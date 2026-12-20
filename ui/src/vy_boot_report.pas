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

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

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
    Result.Message := 'СТОП: критичних збоїв ';
    { без Format: у ядрі його немає, і він же падає на кирилиці }
    if EssentialFailed < 10 then
      Result.Message := Result.Message + Chr(Ord('0') + EssentialFailed)
    else
      Result.Message := Result.Message + '>9';
  end
  else if DegradableFailed > 0 then
  begin
    Result.Verdict := bvWarnAndContinue;
    Result.Message := 'увага: часткових збоїв';
  end
  else
    Result.Verdict := bvContinue;
end;

function DecisionHasTrace(const D: TBootDecision): Boolean;
begin
  Result := D.Message <> '';
end;

end.
