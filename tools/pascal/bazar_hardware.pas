{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Вибір готового пакета за апаратним класом x86-64-v1..v4.
  Рівень CPU сюди передає wsm.cpu (TWsmCpuInfo.Level); цей модуль не дублює CPUID.
}
{$mode objfpc}{$H+}
unit bazar_hardware;

interface

type
  TBazarPackageVariant = record
    PackageId: string;    { спільне ім'я-версія, без хешу вмісту }
    ArchivePath: string;
    ArchiveHash: string;  { повний SHA-256 NAR, підтверджений під час інспекції }
    HardwareLevel: Byte;  { 1..4 }
  end;

  TBazarPackageVariantArray = array of TBazarPackageVariant;

{ Приймає рівень від wsm.cpu: тільки v1..v4. }
function BazarParseCpuLevel(const Value: string; out Level: Byte): Boolean;
function BazarCpuLevelName(Level: Byte): string;

{ Вибирає найвищий доступний клас, що не перевищує CPU.
  Кандидати мають бути варіантами одного PackageId; однаковий клас двічі
  вважається неоднозначним і відхиляється. SelectedIndex — індекс у Variants. }
function BazarSelectVariant(const Variants: TBazarPackageVariantArray;
  CpuLevel: Byte; out SelectedIndex: LongInt; out ErrorText: string): Boolean;

implementation

uses
  SysUtils;

function BazarParseCpuLevel(const Value: string; out Level: Byte): Boolean;
begin
  Level := 0;
  if Value = 'v1' then Level := 1
  else if Value = 'v2' then Level := 2
  else if Value = 'v3' then Level := 3
  else if Value = 'v4' then Level := 4;
  Result := Level <> 0;
end;

function BazarCpuLevelName(Level: Byte): string;
begin
  if (Level >= 1) and (Level <= 4) then
    Result := 'v' + IntToStr(Level)
  else
    Result := 'невідомий';
end;

function BazarSelectVariant(const Variants: TBazarPackageVariantArray;
  CpuLevel: Byte; out SelectedIndex: LongInt; out ErrorText: string): Boolean;
var
  I, J, BestLevel: LongInt;
  PackageId: string;
begin
  Result := False;
  SelectedIndex := -1;
  ErrorText := '';
  if (CpuLevel < 1) or (CpuLevel > 4) then
  begin
    ErrorText := 'рівень CPU має бути в межах x86-64-v1..v4';
    Exit;
  end;
  if Length(Variants) = 0 then
  begin
    ErrorText := 'не передано жодного варіанта пакета';
    Exit;
  end;

  PackageId := Variants[0].PackageId;
  if PackageId = '' then
  begin
    ErrorText := 'варіант не має ідентичності пакета';
    Exit;
  end;

  BestLevel := 0;
  for I := 0 to High(Variants) do
  begin
    if Variants[I].PackageId <> PackageId then
    begin
      ErrorText := 'кандидати належать різним пакетам';
      Exit;
    end;
    if (Variants[I].HardwareLevel < 1) or (Variants[I].HardwareLevel > 4) then
    begin
      ErrorText := 'варіант має недопустимий апаратний клас';
      Exit;
    end;
    for J := 0 to I - 1 do
      if Variants[J].HardwareLevel = Variants[I].HardwareLevel then
      begin
        ErrorText := 'неоднозначність: апаратний клас ' +
          BazarCpuLevelName(Variants[I].HardwareLevel) + ' передано двічі';
        Exit;
      end;
    if (Variants[I].HardwareLevel <= CpuLevel) and
       (Variants[I].HardwareLevel > BestLevel) then
    begin
      BestLevel := Variants[I].HardwareLevel;
      SelectedIndex := I;
    end;
  end;

  if SelectedIndex < 0 then
  begin
    ErrorText := 'немає сумісного варіанта для CPU x86-64-' +
      BazarCpuLevelName(CpuLevel);
    Exit;
  end;
  Result := True;
end;

end.
