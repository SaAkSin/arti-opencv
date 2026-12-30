{ Puts the components on the palette of the IDE. Programs do not use this unit. }
unit OpenCVReg;

interface

procedure Register;

implementation

{$R OpenCVReg.dcr}

uses
  Classes, ArtiOpenCV.Components;

procedure Register;
begin
  RegisterComponents('Vision', [TCvFilter, TCvQRDetector]);
end;

end.
