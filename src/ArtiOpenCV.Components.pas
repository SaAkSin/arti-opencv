{ Components that change pictures with OpenCV and find QR codes in them. ArtiOpenCV.Images does the work, and has more
  for programs that need several steps. }
unit ArtiOpenCV.Components;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Types, Classes, Vcl.Graphics, ArtiOpenCV.Images;

type
  TCvCode = ArtiOpenCV.Images.TCvCode;

  TCvFilterKind = (
    { Only the size, the colors and the light change }
    fkNone,
    { Radius }
    fkBlur, fkGaussianBlur, fkMedianBlur, fkSmooth,
    { Radius, Amount }
    fkSharpen,
    { LowLevel, Level }
    fkEdges,
    { Level }
    fkThreshold,
    { Finds the level itself }
    fkAutoThreshold,
    { Radius, Offset }
    fkAdaptiveThreshold,
    { Radius }
    fkErode, fkDilate, fkOpen, fkClose,
    fkEqualize);

  { Makes another picture out of one: first the size, then gray and the colors, then the filter }
  TCvFilter = class(TComponent)
  private
    FKind: TCvFilterKind;
    FRadius, FAmount, FLevel, FLowLevel, FOffset: Integer;
    FMaxWidth, FMaxHeight: Integer;
    FGrayscale, FInverted: Boolean;
    FBrightness, FContrast, FSaturation: Integer;
    FUsedLevel: Integer;
    procedure SetRadius(Value: Integer);
    procedure SetAmount(Value: Integer);
    procedure SetLevel(Value: Integer);
    procedure SetLowLevel(Value: Integer);
    procedure SetMaxWidth(Value: Integer);
    procedure SetMaxHeight(Value: Integer);
    procedure SetBrightness(Value: Integer);
    procedure SetContrast(Value: Integer);
    procedure SetSaturation(Value: Integer);
  public
    constructor Create(AOwner: TComponent); override;
    { The caller frees the result. The source stays as it is. }
    function Apply(Source: TGraphic): TBitmap; overload;
    { Changes the image }
    procedure Apply(Image: TCvImage); overload;
    { The level that fkAutoThreshold found the last time }
    property UsedLevel: Integer read FUsedLevel;
  published
    property Kind: TCvFilterKind read FKind write FKind default fkNone;
    { How far the filter looks around each pixel. 1 is 3 x 3 pixels. }
    property Radius: Integer read FRadius write SetRadius default 2;
    { Percent, for fkSharpen }
    property Amount: Integer read FAmount write SetAmount default 100;
    { Up to 255 for the thresholds. For fkEdges, a change above it starts a line, and one above LowLevel continues it. }
    property Level: Integer read FLevel write SetLevel default 128;
    property LowLevel: Integer read FLowLevel write SetLowLevel default 50;
    { fkAdaptiveThreshold: how much darker than its surroundings a pixel has to be to get black }
    property Offset: Integer read FOffset write FOffset default 10;
    { The picture fits into this size and keeps its proportions. It never gets larger. 0 is no limit. }
    property MaxWidth: Integer read FMaxWidth write SetMaxWidth default 0;
    property MaxHeight: Integer read FMaxHeight write SetMaxHeight default 0;
    property Grayscale: Boolean read FGrayscale write FGrayscale default False;
    { After the filter }
    property Inverted: Boolean read FInverted write FInverted default False;
    { From -255 to 255 }
    property Brightness: Integer read FBrightness write SetBrightness default 0;
    { Percent }
    property Contrast: Integer read FContrast write SetContrast default 100;
    property Saturation: Integer read FSaturation write SetSaturation default 100;
  end;

  { Finds the QR codes in a picture and reads them }
  TCvQRDetector = class(TComponent)
  private
    FMaxSize: Integer;
    FMarkColor: TColor;
    FMarkWidth: Integer;
    procedure SetMaxSize(Value: Integer);
    procedure SetMarkWidth(Value: Integer);
  public
    constructor Create(AOwner: TComponent); override;
    { All codes, also those that were found but cannot be read }
    function Detect(Source: TGraphic): TArray<TCvCode>;
    { The text of the first code that can be read, or nothing }
    function Read(Source: TGraphic): string;
    { Draws a frame around each code }
    procedure Mark(Bitmap: TBitmap; const Codes: TArray<TCvCode>);
  published
    { Larger pictures are searched at this size, which is faster. The corners are always those of the picture itself.
      0 is no limit. }
    property MaxSize: Integer read FMaxSize write SetMaxSize default 0;
    property MarkColor: TColor read FMarkColor write FMarkColor default clLime;
    property MarkWidth: Integer read FMarkWidth write SetMarkWidth default 3;
  end;

{ Copies the pixels. The caller frees the result. What is no bitmap or picture file gets a white background. }
function ImageOf(Source: TGraphic): TCvImage;
function BitmapOf(Image: TCvImage): TBitmap;

implementation

uses
  Math, Vcl.Imaging.Files, ArtiOpenCV.Lib;

{ Takes the alpha out of premultiplied colors }
procedure Divide(var Pixels: TBytes);
var
  I, J, Alpha: Integer;
begin
  for I := 0 to Length(Pixels) div 4 - 1 do
  begin
    Alpha := Pixels[I * 4 + 3];
    if Alpha in [1..254] then
      for J := I * 4 to I * 4 + 2 do
        Pixels[J] := Min(255, (Pixels[J] * 255 + Alpha div 2) div Alpha);
  end;
end;

function ImageOf(Source: TGraphic): TCvImage;
var
  Bitmap: TBitmap;
  Format: TCvPixels;
  Pixels: TBytes;
  Line, Y: Integer;
begin
  if (Source = nil) or Source.Empty then
    raise EOpenCV.Create('The picture is empty.');
  { A copy, because reading the pixels of the source would count as a change of it }
  Bitmap := TBitmap.Create;
  try
    if Source is TBitmap then
      Bitmap.Assign(Source)
    else if Source is TFileGraphic then
      { Drawing it would lose the alpha. }
      TFileGraphic(Source).AssignTo(Bitmap)
    else
    begin
      Bitmap.PixelFormat := pf24bit;
      Bitmap.SetSize(Source.Width, Source.Height);
      Bitmap.Canvas.Brush.Color := clWhite;
      Bitmap.Canvas.FillRect(Rect(0, 0, Bitmap.Width, Bitmap.Height));
      Bitmap.Canvas.Draw(0, 0, Source);
    end;
    Bitmap.PixelFormat := pf32bit;
    if Bitmap.AlphaFormat = afIgnored then
      Format := cpBGRX
    else
      Format := cpBGRA;
    Pixels := nil;
    Line := Bitmap.Width * 4;
    SetLength(Pixels, NativeInt(Line) * Bitmap.Height);
    for Y := 0 to Bitmap.Height - 1 do
      Move(Bitmap.ScanLine[Y]^, Pixels[NativeInt(Y) * Line], Line);
    if Bitmap.AlphaFormat = afPremultiplied then
      Divide(Pixels);
    Result := TCvImage.Create(@Pixels[0], Bitmap.Width, Bitmap.Height, Format);
  finally
    Bitmap.Free;
  end;
end;

function BitmapOf(Image: TCvImage): TBitmap;
var
  Pixels: TBytes;
  Line, Y: Integer;
begin
  Pixels := Image.Store(cpBGRA);
  Line := Image.Width * 4;
  Result := TBitmap.Create;
  try
    Result.PixelFormat := pf32bit;
    if Image.HasAlpha then
      Result.AlphaFormat := afDefined;
    Result.SetSize(Image.Width, Image.Height);
    for Y := 0 to Image.Height - 1 do
      Move(Pixels[NativeInt(Y) * Line], Result.ScanLine[Y]^, Line);
  except
    Result.Free;
    raise;
  end;
end;

{ TCvFilter }

constructor TCvFilter.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FRadius := 2;
  FAmount := 100;
  FLevel := 128;
  FLowLevel := 50;
  FOffset := 10;
  FContrast := 100;
  FSaturation := 100;
end;

procedure TCvFilter.SetRadius(Value: Integer);
begin
  FRadius := EnsureRange(Value, 1, 1000);
end;

procedure TCvFilter.SetAmount(Value: Integer);
begin
  FAmount := EnsureRange(Value, 0, 10000);
end;

procedure TCvFilter.SetLevel(Value: Integer);
begin
  FLevel := Max(0, Value);
end;

procedure TCvFilter.SetLowLevel(Value: Integer);
begin
  FLowLevel := Max(0, Value);
end;

procedure TCvFilter.SetMaxWidth(Value: Integer);
begin
  FMaxWidth := Max(0, Value);
end;

procedure TCvFilter.SetMaxHeight(Value: Integer);
begin
  FMaxHeight := Max(0, Value);
end;

procedure TCvFilter.SetBrightness(Value: Integer);
begin
  FBrightness := EnsureRange(Value, -255, 255);
end;

procedure TCvFilter.SetContrast(Value: Integer);
begin
  FContrast := Max(0, Value);
end;

procedure TCvFilter.SetSaturation(Value: Integer);
begin
  FSaturation := Max(0, Value);
end;

procedure TCvFilter.Apply(Image: TCvImage);
begin
  Image.Fit(FMaxWidth, FMaxHeight);
  if FGrayscale then
    Image.Gray;
  if (FBrightness <> 0) or (FContrast <> 100) or (FSaturation <> 100) then
    Image.Adjust(FBrightness, FContrast / 100, FSaturation / 100);
  case FKind of
    fkBlur: Image.Blur(cbBox, FRadius);
    fkGaussianBlur: Image.Blur(cbGaussian, FRadius);
    fkMedianBlur: Image.Blur(cbMedian, FRadius);
    fkSmooth: Image.Blur(cbKeepEdges, FRadius);
    fkSharpen: Image.Sharpen(FRadius, FAmount / 100);
    { Which one is lower does not depend on the order in which a form sets them. }
    fkEdges: Image.Edges(Min(FLowLevel, FLevel), Max(FLowLevel, FLevel));
    fkThreshold: Image.Threshold(FLevel);
    fkAutoThreshold: FUsedLevel := Round(Image.Threshold);
    fkAdaptiveThreshold: Image.AdaptiveThreshold(FRadius, FOffset);
    fkErode: Image.Morph(cmErode, FRadius);
    fkDilate: Image.Morph(cmDilate, FRadius);
    fkOpen: Image.Morph(cmOpen, FRadius);
    fkClose: Image.Morph(cmClose, FRadius);
    fkEqualize: Image.Equalize;
  end;
  if FInverted then
    Image.Invert;
end;

function TCvFilter.Apply(Source: TGraphic): TBitmap;
var
  Image: TCvImage;
begin
  Image := ImageOf(Source);
  try
    Apply(Image);
    Result := BitmapOf(Image);
  finally
    Image.Free;
  end;
end;

{ TCvQRDetector }

constructor TCvQRDetector.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FMarkColor := clLime;
  FMarkWidth := 3;
end;

procedure TCvQRDetector.SetMaxSize(Value: Integer);
begin
  FMaxSize := Max(0, Value);
end;

procedure TCvQRDetector.SetMarkWidth(Value: Integer);
begin
  FMarkWidth := Max(1, Value);
end;

function TCvQRDetector.Detect(Source: TGraphic): TArray<TCvCode>;
var
  Image: TCvImage;
  FactorX, FactorY: Double;
  I, J: Integer;
begin
  Image := ImageOf(Source);
  try
    Image.Gray;
    Image.Fit(FMaxSize, FMaxSize);
    Result := Image.FindQRCodes;
    FactorX := Source.Width / Image.Width;
    FactorY := Source.Height / Image.Height;
    for I := 0 to High(Result) do
      for J := 0 to 3 do
      begin
        Result[I].Corners[J].X := Result[I].Corners[J].X * FactorX;
        Result[I].Corners[J].Y := Result[I].Corners[J].Y * FactorY;
      end;
  finally
    Image.Free;
  end;
end;

function TCvQRDetector.Read(Source: TGraphic): string;
var
  Code: TCvCode;
begin
  Result := '';
  for Code in Detect(Source) do
    if Code.Text <> '' then
      Exit(Code.Text);
end;

procedure TCvQRDetector.Mark(Bitmap: TBitmap; const Codes: TArray<TCvCode>);
var
  Code: TCvCode;
  Points: array[0..4] of TPoint;
  I: Integer;
begin
  for Code in Codes do
  begin
    for I := 0 to 4 do
      Points[I] := Point(Round(Code.Corners[I mod 4].X), Round(Code.Corners[I mod 4].Y));
    Bitmap.Canvas.Pen.Color := FMarkColor;
    Bitmap.Canvas.Pen.Width := FMarkWidth;
    Bitmap.Canvas.Polyline(Points);
  end;
end;

end.
