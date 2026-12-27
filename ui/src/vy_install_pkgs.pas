{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Пакети покоління для вікна інсталятора (#1654): ЛИШЕ ПОКАЗ.

  Вікно не читає ні теки, ні кешу: те саме UI збирається в host і в ядро. Джерело пакетів це
  процедура TPkgSource (без класів і динамічних масивів: ратчет "простої підмножини"): host
  підставляє читач кешу, ядро поки не підставляє нічого. Звіт без підтвердженого вмісту не
  показується як "готово": замість списку вікно каже, чому списку нема.

  Модуль не рахує хешів, не перевіряє NAR і не встановлює: він лише зводить звіт джерела до
  безпечного тексту. Тому він не підстава дозволити запис; дозвіл дає план і згода (#1652).
}
unit vy_install_pkgs;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  PkgItemMax = 256;
  PkgSizeMax = Int64(4) * 1024 * 1024 * 1024;

type
  TPkgId = string[99];        { ім'я-версія-7hex }
  TPkgText = string[200];     { причина відмови }
  TPkgSize = string[24];      { '425 МіБ' }
  TPkgPath = string[255];     { тека джерела пакетів }

  TPkgItem = record
    Id: TPkgId;
    Size: Int64;       { байти нестисненого NAR }
  end;

  TPkgReport = record
    Available: Boolean;
    Refusal: TPkgText;   { причина, коли Available = False }
    Generation: Int64;
    Count: LongInt;
    Items: array[0..PkgItemMax - 1] of TPkgItem;
  end;

  { Джерело заповнює звіт заново при кожному виклику. }
  TPkgSource = procedure(var R: TPkgReport);

procedure PkgClear(var R: TPkgReport);

{ Нормалізує звіт на місці: недійсний вміст стає відмовою з причиною, список очищується. }
procedure PkgSettle(var R: TPkgReport);

{ '12 МіБ', '3 КіБ', '512 Б'; ціле округлення вгору, щоб мале не стало "0". }
function PkgSizeText(Bytes: Int64): TPkgSize;

{ Рядки через #10: "Покоління N: пакетів K, разом S" і по рядку на пакет (не більше MaxLines,
  решта зводиться до "...ще N"). Порожній рядок, якщо звіт недійсний. }
function PkgSummaryText(const R: TPkgReport; MaxLines: LongInt): string;

implementation

procedure PkgClear(var R: TPkgReport);
var
  I: LongInt;
begin
  R.Available := False;
  R.Refusal := '';
  R.Generation := 0;
  R.Count := 0;
  for I := 0 to PkgItemMax - 1 do
  begin
    R.Items[I].Id := '';
    R.Items[I].Size := 0;
  end;
end;

function IntText(V: Int64): TPkgSize;
begin
  Str(V, IntText);
end;

function IdOk(const Id: TPkgId): Boolean;
var
  I: LongInt;
begin
  IdOk := (Length(Id) >= 9) and (Length(Id) <= 99);
  if not IdOk then
    Exit;
  for I := 1 to Length(Id) do
    if not (Id[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      Exit(False);
end;

{ Порожній рядок, якщо Available-звіт придатний для показу; інакше причина. }
function WhyInvalid(const R: TPkgReport): TPkgText;
var
  I, J: LongInt;
begin
  WhyInvalid := '';
  if (R.Count < 1) or (R.Count > PkgItemMax) then
    Exit('у звіті про пакети хибна кількість: ' + IntText(R.Count));
  if R.Generation < 1 then
    Exit('у звіті про пакети нема номера покоління');
  for I := 0 to R.Count - 1 do
  begin
    if not IdOk(R.Items[I].Id) then
      Exit('у звіті про пакети хибний ідентифікатор N' + IntText(I + 1));
    if (R.Items[I].Size < 1) or (R.Items[I].Size > PkgSizeMax) then
      Exit('у звіті про пакети хибний розмір: ' + R.Items[I].Id);
    for J := 0 to I - 1 do
      if R.Items[J].Id = R.Items[I].Id then
        Exit('у звіті про пакети повторюється ' + R.Items[I].Id);
  end;
end;

procedure PkgSettle(var R: TPkgReport);
var
  Why: TPkgText;
begin
  if R.Available then
  begin
    Why := WhyInvalid(R);
    if Why = '' then
    begin
      R.Refusal := '';
      Exit;
    end;
    R.Refusal := Why;
  end
  else if R.Refusal = '' then
    R.Refusal := 'джерело пакетів не повідомило причини';
  R.Available := False;
  R.Generation := 0;
  R.Count := 0;
end;

function PkgSizeText(Bytes: Int64): TPkgSize;
const
  Ki = Int64(1024);
  Mi = Int64(1024) * 1024;
  Gi = Int64(1024) * 1024 * 1024;
begin
  if Bytes < 0 then
    Bytes := 0;
  if Bytes >= Gi then
    PkgSizeText := IntText((Bytes + Gi - 1) div Gi) + ' ГіБ'
  else if Bytes >= Mi then
    PkgSizeText := IntText((Bytes + Mi - 1) div Mi) + ' МіБ'
  else if Bytes >= Ki then
    PkgSizeText := IntText((Bytes + Ki - 1) div Ki) + ' КіБ'
  else
    PkgSizeText := IntText(Bytes) + ' Б';
end;

function PkgSummaryText(const R: TPkgReport; MaxLines: LongInt): string;
var
  I, Shown: LongInt;
  Total: Int64;
begin
  PkgSummaryText := '';
  if (not R.Available) or (WhyInvalid(R) <> '') then
    Exit;
  Total := 0;
  for I := 0 to R.Count - 1 do
    Inc(Total, R.Items[I].Size);
  PkgSummaryText := 'Покоління ' + IntText(R.Generation) + ': пакетів ' + IntText(R.Count) +
    ', разом ' + PkgSizeText(Total);
  if MaxLines < 1 then
    Exit;
  Shown := R.Count;
  if Shown > MaxLines then
    Shown := MaxLines;
  for I := 0 to Shown - 1 do
    PkgSummaryText := PkgSummaryText + #10 + R.Items[I].Id + '  ' + PkgSizeText(R.Items[I].Size);
  if Shown < R.Count then
    PkgSummaryText := PkgSummaryText + #10 + '...ще ' + IntText(R.Count - Shown);
end;

end.
