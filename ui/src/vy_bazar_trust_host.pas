{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Host-only міст між desktop runner та Bazar trust store.
  UI/core бачить лише callback-контракт і не імпортує Bazar/SysUtils модулі.
}
unit vy_bazar_trust_host;

{$mode objfpc}{$H+}

interface

{ Підписант повертається лише після повторного NAR-хешування каталогу пакета
  та успішного читання hash-bound receipt у Bazar trust store. }
function DeskPackageReadBazarTrust(const BazarRoot, PackageId, PackageDir: string;
  out SignerName, SignerFingerprint, ErrorText: string): Boolean;

implementation

uses
  bazar_trust_store;

function DeskPackageReadBazarTrust(const BazarRoot, PackageId, PackageDir: string;
  out SignerName, SignerFingerprint, ErrorText: string): Boolean;
begin
  Result := ReadPackageTrustReceiptForDir(BazarRoot, PackageId, PackageDir,
    SignerName, SignerFingerprint, ErrorText);
end;

end.
