{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Пакети покоління для вікна інсталятора (#1654): ЛИШЕ ПОКАЗ.

  Вікно не читає ні теки, ні кешу: те саме UI збирається в host і в ядро. Джерело пакетів це
  абстрактний TPkgProvider (як THwProvider): host підставляє читач bazar_source, який уже
  перевірив усі пакети до запису, ядро поки не підставляє нічого. Звіт без підтвердженого
  вмісту не показується як «готово»: замість списку вікно каже, чому списку нема.

  Модуль не рахує хешів, не перевіряє NAR і не встановлює: він лише зводить звіт провайдера
  до безпечного тексту. Тому він не підстава дозволити запис; дозвіл дає план і згода (#1652).
}
unit vy_install_pkgs;

{$mode objfpc}{$H+}

interface

const
  PkgItemMax = 256;
  PkgSizeMax = Int64(4) * 1024 * 1024 * 1024;

type
  TPkgItem = record
    Id: string;        { ім'я-версія-7hex }
    Size: Int64;       { байти нестисненого NAR }
  end;
  TPkgItems = array of TPkgItem;

  TPkgReport = record
    Available: Boolean;
    Refusal: string;     { причина, коли Available = False }
    Generation: Int64;
    Items: TPkgItems;
  end;

  TPkgProvider = class
  public
    function Report: TPkgReport; virtual; abstract;
  end;

  TStaticPkgProvider = class(TPkgProvider)
  private
    FReport: TPkgReport;
  public
    constructor Create(const A: TPkgReport);
    function Report: TPkgReport; override;
  end;

procedure PkgClear(out R: TPkgReport);

{ Звіт, якому можна довіряти для показу: нормалізує недійсний вміст до відмови з причиною. }
function PkgNormalize(const R: TPkgReport): TPkgReport;

{ '12 МіБ', '3 КіБ', '512 Б'; ціле округлення вгору, щоб мале не стало «0». }
function PkgSizeText(Bytes: Int64): string;

{ Рядки через #10: «Покоління N: K пакетів, разом S» і по рядку на пакет (не більше MaxLines,
  решта зводиться до «…ще N»). Порожній рядок, якщо звіту нема. }
function PkgSummaryText(const R: TPkgReport; MaxLines: LongInt): string;

implementation

constructor TStaticPkgProvider.Create(const A: TPkgReport);
begin
  inherited Create;
  FReport := A;
end;

function TStaticPkgProvider.Report: TPkgReport;
begin
  Result := FReport;
end;

procedure PkgClear(out R: TPkgReport);
begin
  R.Available := False;
  R.Refusal := '';
  R.Generation := 0;
  SetLength(R.Items, 0);
end;

function IntText(V: Int64): string;
begin
  Str(V, Result);
end;

function IdOk(const Id: string): Boolean;
var
  I: LongInt;
begin
  Result := (Length(Id) >= 9) and (Length(Id) <= 99);
  if not Result then
    Exit;
  for I := 1 to Length(Id) do
    if not (Id[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      Exit(False);
end;

function PkgNormalize(const R: TPkgReport): TPkgReport;
var
  I, J: LongInt;
  Seen: Boolean;
begin
  Result := R;
  if not R.Available then
  begin
    if Result.Refusal = '' then
      Result.Refusal := 'джерело пакетів не повідомило причини';
    SetLength(Result.Items, 0);
    Exit;
  end;
  if (Length(R.Items) < 1) or (Length(R.Items) > PkgItemMax) then
  begin
    PkgClear(Result);
    Result.Refusal := 'у звіті про пакети хибна кількість: ' + IntText(Length(R.Items));
    Exit;
  end;
  if R.Generation < 1 then
  begin
    PkgClear(Result);
    Result.Refusal := 'у звіті про пакети нема номера покоління';
    Exit;
  end;
  for I := 0 to High(R.Items) do
  begin
    if not IdOk(R.Items[I].Id) then
    begin
      PkgClear(Result);
      Result.Refusal := 'у звіті про пакети хибний ідентифікатор №' + IntText(I + 1);
      Exit;
    end;
    if (R.Items[I].Size < 1) or (R.Items[I].Size > PkgSizeMax) then
    begin
      PkgClear(Result);
      Result.Refusal := 'у звіті про пакети хибний розмір: ' + R.Items[I].Id;
      Exit;
    end;
    Seen := False;
    for J := 0 to I - 1 do
      if R.Items[J].Id = R.Items[I].Id then
        Seen := True;
    if Seen then
    begin
      PkgClear(Result);
      Result.Refusal := 'у звіті про пакети повторюється ' + R.Items[I].Id;
      Exit;
    end;
  end;
  Result.Refusal := '';
end;

function PkgSizeText(Bytes: Int64): string;
const
  Ki = Int64(1024);
  Mi = Int64(1024) * 1024;
  Gi = Int64(1024) * 1024 * 1024;
begin
  if Bytes < 0 then
    Bytes := 0;
  if Bytes >= Gi then
    Result := IntText((Bytes + Gi - 1) div Gi) + ' ГіБ'
  else if Bytes >= Mi then
    Result := IntText((Bytes + Mi - 1) div Mi) + ' МіБ'
  else if Bytes >= Ki then
    Result := IntText((Bytes + Ki - 1) div Ki) + ' КіБ'
  else
    Result := IntText(Bytes) + ' Б';
end;

function PkgSummaryText(const R: TPkgReport; MaxLines: LongInt): string;
var
  N: TPkgReport;
  I, Shown: LongInt;
  Total: Int64;
begin
  Result := '';
  N := PkgNormalize(R);
  if not N.Available then
    Exit;
  Total := 0;
  for I := 0 to High(N.Items) do
    Inc(Total, N.Items[I].Size);
  Result := 'Покоління ' + IntText(N.Generation) + ': пакетів ' + IntText(Length(N.Items)) +
    ', разом ' + PkgSizeText(Total);
  if MaxLines < 1 then
    Exit;
  Shown := Length(N.Items);
  if Shown > MaxLines then
    Shown := MaxLines;
  for I := 0 to Shown - 1 do
    Result := Result + #10 + N.Items[I].Id + '  ' + PkgSizeText(N.Items[I].Size);
  if Shown < Length(N.Items) then
    Result := Result + #10 + '…ще ' + IntText(Length(N.Items) - Shown);
end;

end.
