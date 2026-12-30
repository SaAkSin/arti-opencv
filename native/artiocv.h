/* The C interface to the parts of OpenCV that the package uses. src/ArtiOpenCV.Lib.pas declares the same in Pascal.
   A function that returns int returns 0, or -1 with the reason in artiocv_last_error of the same thread. No exception
   leaves it, and the floating point errors that the caller has turned on are off meanwhile. Different threads may work
   with different images at the same time. */
#ifndef ARTIOCV_H
#define ARTIOCV_H

#include <stdint.h>

#if defined(_WIN32) && defined(ARTIOCV_BUILD)
#define ARTIOCV_API __declspec(dllexport)
#elif defined(__GNUC__)
#define ARTIOCV_API __attribute__((visibility("default")))
#else
#define ARTIOCV_API
#endif

/* Goes up with every change that an older ArtiOpenCV.Lib would not understand. */
#define ARTIOCV_INTERFACE 1

#ifdef __cplusplus
extern "C" {
#endif

/* The order of the bytes of a pixel. Alpha is not premultiplied. The fourth byte of BGRX is ignored, and written
   as 255. */
enum { ARTIOCV_FORMAT_GRAY = 1, ARTIOCV_FORMAT_BGR = 3, ARTIOCV_FORMAT_BGRA = 4, ARTIOCV_FORMAT_BGRX = 5 };
enum { ARTIOCV_BLUR_BOX = 0, ARTIOCV_BLUR_GAUSSIAN = 1, ARTIOCV_BLUR_MEDIAN = 2, ARTIOCV_BLUR_KEEP_EDGES = 3 };
enum { ARTIOCV_ERODE = 0, ARTIOCV_DILATE = 1, ARTIOCV_OPEN = 2, ARTIOCV_CLOSE = 3 };
/* Around x, around y, by 180 degrees, by 90 degrees clockwise, by 90 degrees counterclockwise */
enum { ARTIOCV_FLIP_VERTICAL = 0, ARTIOCV_FLIP_HORIZONTAL = 1, ARTIOCV_ROTATE_180 = 2, ARTIOCV_ROTATE_RIGHT = 3,
  ARTIOCV_ROTATE_LEFT = 4 };

typedef struct artiocv_image artiocv_image;
typedef struct artiocv_codes artiocv_codes;

ARTIOCV_API int artiocv_interface(void);
/* Such as "5.1.0" */
ARTIOCV_API const char *artiocv_opencv_version(void);
ARTIOCV_API const char *artiocv_build_information(void);
ARTIOCV_API const char *artiocv_last_error(void);

/* Copies the pixels. The first row is the upper one, and stride is the distance of the rows in bytes. */
ARTIOCV_API artiocv_image *artiocv_image_load(const uint8_t *pixels, int width, int height, int64_t stride, int format);
ARTIOCV_API artiocv_image *artiocv_image_copy(const artiocv_image *image);
ARTIOCV_API void artiocv_image_free(artiocv_image *image);
ARTIOCV_API int artiocv_image_width(const artiocv_image *image);
ARTIOCV_API int artiocv_image_height(const artiocv_image *image);
ARTIOCV_API int artiocv_image_is_gray(const artiocv_image *image);
ARTIOCV_API int artiocv_image_has_alpha(const artiocv_image *image);
ARTIOCV_API int artiocv_image_store(const artiocv_image *image, uint8_t *pixels, int64_t stride, int format);

/* These change the image. A radius of 1 looks at 3 x 3 pixels. */
ARTIOCV_API int artiocv_gray(artiocv_image *image);
ARTIOCV_API int artiocv_invert(artiocv_image *image);
/* brightness is added, from -255 to 255. contrast and saturation are factors, 1 changes nothing. */
ARTIOCV_API int artiocv_adjust(artiocv_image *image, double brightness, double contrast, double saturation);
ARTIOCV_API int artiocv_blur(artiocv_image *image, int kind, int radius);
ARTIOCV_API int artiocv_sharpen(artiocv_image *image, int radius, double amount);
/* White lines on black. Changes above high start a line, and those above low continue it. */
ARTIOCV_API int artiocv_edges(artiocv_image *image, double low, double high);
/* White above the level, black below. With a negative level it is found from the image. used may be null. */
ARTIOCV_API int artiocv_threshold(artiocv_image *image, double level, double *used);
/* White where a pixel is brighter than its surroundings less the offset */
ARTIOCV_API int artiocv_adaptive_threshold(artiocv_image *image, int radius, double offset);
ARTIOCV_API int artiocv_morph(artiocv_image *image, int kind, int radius);
/* More contrast in each part of the image. limit is about 2 to 4. */
ARTIOCV_API int artiocv_equalize(artiocv_image *image, double limit);
ARTIOCV_API int artiocv_resize(artiocv_image *image, int width, int height);
ARTIOCV_API int artiocv_turn(artiocv_image *image, int kind);
ARTIOCV_API int artiocv_crop(artiocv_image *image, int x, int y, int width, int height);

/* All QR codes in the image, also those that cannot be read */
ARTIOCV_API artiocv_codes *artiocv_qr_find(const artiocv_image *image);
ARTIOCV_API void artiocv_codes_free(artiocv_codes *codes);
ARTIOCV_API int artiocv_codes_count(const artiocv_codes *codes);
/* x and y of the four corners, which start with the upper left one of the code and go clockwise */
ARTIOCV_API int artiocv_codes_corners(const artiocv_codes *codes, int index, float *corners);
/* The bytes belong to the codes. Codes with Japanese may have Shift JIS, and utf8 is 0 then. No bytes: it cannot be
   read. */
ARTIOCV_API const char *artiocv_codes_text(const artiocv_codes *codes, int index, int *size, int *utf8);

#ifdef __cplusplus
}
#endif
#endif
