{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Пакети покол╕ння для в╕кна ╕нсталятора (#1654): ЛИШЕ ПОКАЗ.

  В╕кно не чита╓ н╕ теки, н╕ кешу: те саме UI збира╓ться в host ╕ в ядро. Джерело пакет╕в це
  процедура TPkgSource (без клас╕в ╕ динам╕чних масив╕в: ратчет "просто╖ п╕дмножини"): host
  п╕дставля╓ читач кешу, ядро поки не п╕дставля╓ н╕чого. Зв╕т без п╕дтвердженого вм╕сту не
  показу╓ться як "готово": зам╕сть списку в╕кно каже, чому списку нема.

  Модуль не раху╓ хеш╕в, не перев╕ря╓ NAR ╕ не встановлю╓: в╕н лише зводить зв╕т джерела до
  безпечного тексту. Тому в╕н не п╕дстава дозволити запис; дозв╕л да╓ план ╕ згода (#1652).
}
unit vy_install_pkgs;

{$mode objfpc}{$H+}

interface

const
  PkgItemMax = 256;
  PkgSizeMax = Int64(4) * 1024 * 1024 * 1024;

type
  TPkgId = string[99];        { ╕м'я-верс╕я-7hex }
  TPkgText = string[200];     { причина в╕дмови }
  TPkgSize = string[24];      { '425 М╕Б' }
  TPkgPath = string[255];     { тека джерела пакет╕в }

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

  { Джерело заповню╓ зв╕т заново при кожному виклику. }
  TPkgSource = procedure(out R: TPkgReport);

procedure PkgClear(out R: TPkgReport);

{ Нормал╕зу╓ зв╕т на м╕сц╕: нед╕йсний вм╕ст ста╓ в╕дмовою з причиною, список очищу╓ться. }
procedure PkgSettle(var R: TPkgReport);

{ '12 М╕Б', '3 К╕Б', '512 Б'; ц╕ле округлення вгору, щоб мале не стало "0". }
function PkgSizeText(Bytes: Int64): TPkgSize;

{ Рядки через #10: "Покол╕ння N: пакет╕в K, разом S" ╕ по рядку на пакет (не б╕льше MaxLines,
  решта зводиться до "...ще N"). Порожн╕й рядок, якщо зв╕т нед╕йсний. }
function PkgSummaryText(const R: TPkgReport; MaxLines: LongInt): string;

implementation

procedure PkgClear(out R: TPkgReport);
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
  Str(V, Result);
end;

function IdOk(const Id: TPkgId): Boolean;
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

{ Порожн╕й рядок, якщо Available-зв╕т придатний для показу; ╕накше причина. }
function WhyInvalid(const R: TPkgReport): TPkgText;
var
  I, J: LongInt;
begin
  Result := '';
  if (R.Count < 1) or (R.Count > PkgItemMax) then
    Exit(#$D5' '#$DA#$D7#$A6#$D4#$A6' '#$D0#$D2#$CF' '#$D0#$C1#$CB#$C5#$D4#$C9' '#$C8#$C9#$C2#$CE#$C1' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8': ' + IntText(R.Count));
  if R.Generation < 1 then
    Exit(#$D5' '#$DA#$D7#$A6#$D4#$A6' '#$D0#$D2#$CF' '#$D0#$C1#$CB#$C5#$D4#$C9' '#$CE#$C5#$CD#$C1' '#$CE#$CF#$CD#$C5#$D2#$C1' '#$D0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1);
  for I := 0 to R.Count - 1 do
  begin
    if not IdOk(R.Items[I].Id) then
      Exit(#$D5' '#$DA#$D7#$A6#$D4#$A6' '#$D0#$D2#$CF' '#$D0#$C1#$CB#$C5#$D4#$C9' '#$C8#$C9#$C2#$CE#$C9#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$4E#$6F + IntText(I + 1));
    if (R.Items[I].Size < 1) or (R.Items[I].Size > PkgSizeMax) then
      Exit(#$D5' '#$DA#$D7#$A6#$D4#$A6' '#$D0#$D2#$CF' '#$D0#$C1#$CB#$C5#$D4#$C9' '#$C8#$C9#$C2#$CE#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2': ' + R.Items[I].Id);
    for J := 0 to I - 1 do
      if R.Items[J].Id = R.Items[I].Id then
        Exit(#$D5' '#$DA#$D7#$A6#$D4#$A6' '#$D0#$D2#$CF' '#$D0#$C1#$CB#$C5#$D4#$C9' '#$D0#$CF#$D7#$D4#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1' ' + R.Items[I].Id);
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
    R.Refusal := #$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' '#$CE#$C5' '#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$C9#$CC#$CF' '#$D0#$D2#$C9#$DE#$C9#$CE#$C9;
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
    Result := IntText((Bytes + Gi - 1) div Gi) + ' '#$E7#$A6#$E2
  else if Bytes >= Mi then
    Result := IntText((Bytes + Mi - 1) div Mi) + ' '#$ED#$A6#$E2
  else if Bytes >= Ki then
    Result := IntText((Bytes + Ki - 1) div Ki) + ' '#$EB#$A6#$E2
  else
    Result := IntText(Bytes) + ' '#$E2;
end;

function PkgSummaryText(const R: TPkgReport; MaxLines: LongInt): string;
var
  I, Shown: LongInt;
  Total: Int64;
begin
  Result := '';
  if (not R.Available) or (WhyInvalid(R) <> '') then
    Exit;
  Total := 0;
  for I := 0 to R.Count - 1 do
    Inc(Total, R.Items[I].Size);
  Result := #$F0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1' ' + IntText(R.Generation) + ': '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' ' + IntText(R.Count) +
    ', '#$D2#$C1#$DA#$CF#$CD' ' + PkgSizeText(Total);
  if MaxLines < 1 then
    Exit;
  Shown := R.Count;
  if Shown > MaxLines then
    Shown := MaxLines;
  for I := 0 to Shown - 1 do
    Result := Result + #10 + R.Items[I].Id + '  ' + PkgSizeText(R.Items[I].Size);
  if Shown < R.Count then
    Result := Result + #10 + #$2E#$2E#$2E#$DD#$C5' ' + IntText(R.Count - Shown);
end;

end.
