{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Negative compatibility fixture: every unit interface routine needs a body. }

unit invalid_missing_unit_implementation;

interface

procedure MustBeImplemented;

implementation

end.
