{ Images for the filters of OpenCV, and the detection of QR codes in them. This works without the VCL, so also in
  programs for servers. ArtiOpenCV.Components has the same for bitmaps and forms.

  An image may be used by one thread at a time. Different threads may work with different images. }
unit ArtiOpenCV.Images;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Types, ArtiOpenCV.Lib;

type
  { The bytes of a pixel: gray, or blue, green, red. The fourth is alpha, or cpBGRX ignores it and writes 255. }
  TCvPixels = (cpGray, cpBGR, cpBGRA, cpBGRX);
  { cbKeepEdges smooths areas and leaves the edges between them sharp. It is slow with a large radius. }
  TCvBlur = (cbBox, cbGaussian, cbMedian, cbKeepEdges);
  { Dark parts grow, bright parts grow, small bright spots vanish, small dark spots vanish }
  TCvMorph = (cmErode, cmDilate, cmOpen, cmClose);
  TCvTurn = (ctFlipVertical, ctFlipHorizontal, ctRotate180, ctRotateRight, ctRotateLeft);

  TCvCode = record
    { What the code says. Empty when the code was found but cannot be read, or when its text is in Shift JIS }
    Text: string;
    { The bytes behind the text, for codes with something else than text in UTF-8 }
    Data: TBytes;
    { Of the image: the corner that is the upper left one of the code, and from there clockwise }
    Corners: array[0..3] of TPointF;
    { Whether it could be read }
    function IsRead: Boolean;
    { The smallest rectangle around the corners }
    function Bounds: TRect;
  end;

  { An image of OpenCV. The filters change it, one after the other. }
  TCvImage = class
  private
    FHandle: Pointer;
    procedure Check(Code: Integer);
    function GetWidth: Integer;
    function GetHeight: Integer;
    function GetIsGray: Boolean;
    function GetHasAlpha: Boolean;
    constructor CreateHandle(AHandle: Pointer);
  public
    { Copies the pixels. The upper row is first. Stride is the distance of the rows in bytes, 0 when there is no gap. }
    constructor Create(Pixels: Pointer; AWidth, AHeight: Integer; Format: TCvPixels; Stride: NativeInt = 0);
    destructor Destroy; override;
    function Copy: TCvImage;
    { The pixels of the result go to a place that is large enough for them. }
    procedure Store(Pixels: Pointer; Format: TCvPixels; Stride: NativeInt = 0); overload;
    function Store(Format: TCvPixels): TBytes; overload;

    procedure Gray;
    procedure Invert;
    { Brightness from -255 to 255 is added. For the others, 1 changes nothing. A saturation of 0 is gray. }
    procedure Adjust(Brightness: Double; Contrast: Double = 1; Saturation: Double = 1);
    { A radius of 1 looks at 3 x 3 pixels, one of 2 at 5 x 5. }
    procedure Blur(Kind: TCvBlur; Radius: Integer);
    procedure Sharpen(Radius: Integer; Amount: Double = 1);
    { White lines on black. A change above High starts a line, and one above Low continues it. }
    procedure Edges(Low, High: Double);
    { White above the level and black below }
    procedure Threshold(Level: Double); overload;
    { The same with the level that separates bright and dark best (Otsu), which it returns }
    function Threshold: Double; overload;
    { Compares each pixel with those around it. For pages in uneven light }
    procedure AdaptiveThreshold(Radius: Integer; Offset: Double);
    procedure Morph(Kind: TCvMorph; Radius: Integer);
    { More contrast in dark and bright parts (CLAHE). The limit is about 2 to 4. }
    procedure Equalize(Limit: Double = 2);
    procedure Resize(AWidth, AHeight: Integer);
    { Makes it fit and keeps its proportions. It never gets larger. 0 is no limit. }
    procedure Fit(MaxWidth, MaxHeight: Integer);
    procedure Turn(Kind: TCvTurn);
    procedure Crop(const Part: TRect);

    { All QR codes of the image, also those that were found but cannot be read }
    function FindQRCodes: TArray<TCvCode>;

    property Width: Integer read GetWidth;
    property Height: Integer read GetHeight;
    property IsGray: Boolean read GetIsGray;
    { False too when all pixels are opaque }
    property HasAlpha: Boolean read GetHasAlpha;
  end;

implementation

uses
  Math;

const
  Formats: array[TCvPixels] of Integer = (ARTIOCV_FORMAT_GRAY, ARTIOCV_FORMAT_BGR, ARTIOCV_FORMAT_BGRA, ARTIOCV_FORMAT_BGRX);
  Sizes: array[TCvPixels] of Integer = (1, 3, 4, 4);
  { QRCodeEncoder::ECI_SHIFT_JIS }
  ShiftJis = 20;

{ TCvCode }

function TCvCode.IsRead: Boolean;
begin
  Result := Length(Data) > 0;
end;

function TCvCode.Bounds: TRect;
var
  I: Integer;
  Left, Top, Right, Bottom: Single;
begin
  Left := Corners[0].X;
  Right := Left;
  Top := Corners[0].Y;
  Bottom := Top;
  for I := 1 to 3 do
  begin
    Left := Min(Left, Corners[I].X);
    Right := Max(Right, Corners[I].X);
    Top := Min(Top, Corners[I].Y);
    Bottom := Max(Bottom, Corners[I].Y);
  end;
  Result := Rect(Floor(Left), Floor(Top), Ceil(Right), Ceil(Bottom));
end;

{ TCvImage }

procedure Fail;
begin
  raise EOpenCV.Create('OpenCV: ' + string(artiocv_last_error()));
end;

constructor TCvImage.Create(Pixels: Pointer; AWidth, AHeight: Integer; Format: TCvPixels; Stride: NativeInt);
begin
  inherited Create;
  NeedOpenCV;
  if Stride = 0 then
    Stride := NativeInt(AWidth) * Sizes[Format];
  FHandle := artiocv_image_load(Pixels, AWidth, AHeight, Stride, Formats[Format]);
  if FHandle = nil then
    Fail;
end;

constructor TCvImage.CreateHandle(AHandle: Pointer);
begin
  inherited Create;
  FHandle := AHandle;
end;

destructor TCvImage.Destroy;
begin
  if FHandle <> nil then
    artiocv_image_free(FHandle);
  inherited Destroy;
end;

procedure TCvImage.Check(Code: Integer);
begin
  if Code <> 0 then
    Fail;
end;

function TCvImage.Copy: TCvImage;
var
  Other: Pointer;
begin
  Other := artiocv_image_copy(FHandle);
  if Other = nil then
    Fail;
  Result := TCvImage.CreateHandle(Other);
end;

function TCvImage.GetWidth: Integer;
begin
  Result := artiocv_image_width(FHandle);
end;

function TCvImage.GetHeight: Integer;
begin
  Result := artiocv_image_height(FHandle);
end;

function TCvImage.GetIsGray: Boolean;
begin
  Result := artiocv_image_is_gray(FHandle) <> 0;
end;

function TCvImage.GetHasAlpha: Boolean;
begin
  Result := artiocv_image_has_alpha(FHandle) <> 0;
end;

procedure TCvImage.Store(Pixels: Pointer; Format: TCvPixels; Stride: NativeInt);
begin
  if Stride = 0 then
    Stride := NativeInt(Width) * Sizes[Format];
  Check(artiocv_image_store(FHandle, Pixels, Stride, Formats[Format]));
end;

function TCvImage.Store(Format: TCvPixels): TBytes;
begin
  Result := nil;
  SetLength(Result, NativeInt(Width) * Height * Sizes[Format]);
  Store(@Result[0], Format);
end;

procedure TCvImage.Gray;
begin
  Check(artiocv_gray(FHandle));
end;

procedure TCvImage.Invert;
begin
  Check(artiocv_invert(FHandle));
end;

procedure TCvImage.Adjust(Brightness, Contrast, Saturation: Double);
begin
  Check(artiocv_adjust(FHandle, Brightness, Contrast, Saturation));
end;

procedure TCvImage.Blur(Kind: TCvBlur; Radius: Integer);
begin
  Check(artiocv_blur(FHandle, Ord(Kind), Radius));
end;

procedure TCvImage.Sharpen(Radius: Integer; Amount: Double);
begin
  Check(artiocv_sharpen(FHandle, Radius, Amount));
end;

procedure TCvImage.Edges(Low, High: Double);
begin
  Check(artiocv_edges(FHandle, Low, High));
end;

procedure TCvImage.Threshold(Level: Double);
begin
  { A negative one would ask the library to find it. }
  if Level < 0 then
    raise EOpenCV.Create('The level cannot be negative.');
  Check(artiocv_threshold(FHandle, Level, nil));
end;

function TCvImage.Threshold: Double;
begin
  Result := 0;
  Check(artiocv_threshold(FHandle, -1, @Result));
end;

procedure TCvImage.AdaptiveThreshold(Radius: Integer; Offset: Double);
begin
  Check(artiocv_adaptive_threshold(FHandle, Radius, Offset));
end;

procedure TCvImage.Morph(Kind: TCvMorph; Radius: Integer);
begin
  Check(artiocv_morph(FHandle, Ord(Kind), Radius));
end;

procedure TCvImage.Equalize(Limit: Double);
begin
  Check(artiocv_equalize(FHandle, Limit));
end;

procedure TCvImage.Resize(AWidth, AHeight: Integer);
begin
  Check(artiocv_resize(FHandle, AWidth, AHeight));
end;

procedure TCvImage.Fit(MaxWidth, MaxHeight: Integer);
var
  Factor: Double;
begin
  Factor := 1;
  if MaxWidth > 0 then
    Factor := Min(Factor, MaxWidth / Width);
  if MaxHeight > 0 then
    Factor := Min(Factor, MaxHeight / Height);
  if Factor < 1 then
    Resize(Max(1, Round(Width * Factor)), Max(1, Round(Height * Factor)));
end;

procedure TCvImage.Turn(Kind: TCvTurn);
begin
  Check(artiocv_turn(FHandle, Ord(Kind)));
end;

procedure TCvImage.Crop(const Part: TRect);
begin
  Check(artiocv_crop(FHandle, Part.Left, Part.Top, Part.Right - Part.Left, Part.Bottom - Part.Top));
end;

function TCvImage.FindQRCodes: TArray<TCvCode>;
var
  I, J, Size, Encoding: Integer;
  Codes: Pointer;
  Bytes: PAnsiChar;
  Places: array[0..7] of Single;
begin
  Result := nil;
  Codes := artiocv_qr_find(FHandle);
  if Codes = nil then
    Fail;
  try
    SetLength(Result, artiocv_codes_count(Codes));
    for I := 0 to High(Result) do
    begin
      Check(artiocv_codes_corners(Codes, I, @Places[0]));
      for J := 0 to 3 do
      begin
        Result[I].Corners[J].X := Places[J * 2];
        Result[I].Corners[J].Y := Places[J * 2 + 1];
      end;
      Bytes := artiocv_codes_text(Codes, I, Size, Encoding);
      if (Bytes = nil) or (Size <= 0) then Continue;
      SetLength(Result[I].Data, Size);
      Move(Bytes^, Result[I].Data[0], Size);
      if Encoding <> ShiftJis then
        SetString(Result[I].Text, Bytes, Size);
    end;
  finally
    artiocv_codes_free(Codes);
  end;
end;

end.
