/* See artiocv.h. */
#include "artiocv.h"

#include <algorithm>
#include <cfenv>
#include <cmath>
#include <exception>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>

#include <opencv2/core.hpp>
#include <opencv2/core/utility.hpp>
#include <opencv2/core/utils/logger.hpp>
#include <opencv2/imgproc.hpp>
#include <opencv2/objdetect.hpp>

/* The color has one channel or three. The alpha is empty when all is opaque. */
struct artiocv_image {
  cv::Mat color;
  cv::Mat alpha;
};

struct artiocv_codes {
  struct Code {
    std::vector<cv::Point2f> corners;
    std::string text;
  };
  std::vector<Code> all;
};

namespace {

thread_local std::string last_error;

int quiet(int, const char *, const char *, const char *, int, void *) { return 0; }

/* The errors go to the caller. A program with windows has no console for them. */
void prepare() {
  static const bool done = [] {
    cv::redirectError(quiet);
    cv::utils::logging::setLogLevel(cv::utils::logging::LOG_LEVEL_SILENT);
    return true;
  }();
  (void)done;
}

/* A division by zero raises an exception in Pascal, which C++ does not expect. Afterwards all is as it was. */
class FloatErrors {
 public:
  FloatErrors(const FloatErrors &) = delete;
  FloatErrors &operator=(const FloatErrors &) = delete;
#ifdef __aarch64__
  /* Directly, because fesetenv of macOS does not turn the errors on again. */
  FloatErrors() {
    __asm__ volatile("mrs %0, fpcr" : "=r"(control));
    __asm__ volatile("mrs %0, fpsr" : "=r"(status));
    __asm__ volatile("msr fpcr, %0" : : "r"(control & ~UINT64_C(0x9f00)));
  }
  ~FloatErrors() {
    __asm__ volatile("msr fpsr, %0" : : "r"(status));
    __asm__ volatile("msr fpcr, %0" : : "r"(control));
  }

 private:
  uint64_t control, status;
#else
  FloatErrors() { std::feholdexcept(&environment); }
  ~FloatErrors() { std::fesetenv(&environment); }

 private:
  std::fenv_t environment;
#endif
};

template <typename Result, typename Work>
Result guarded(Result failure, Work work) {
  const FloatErrors errors;
  try {
    prepare();
    return work();
  } catch (const cv::Exception &e) {
    last_error = e.err.empty() ? e.what() : e.err;
  } catch (const std::exception &e) {
    last_error = e.what();
  } catch (...) {
    last_error = "Unknown error";
  }
  return failure;
}

template <typename Work>
int run(Work work) {
  return guarded(-1, [&] {
    work();
    return 0;
  });
}

void need(bool good, const char *problem) {
  if (!good) throw std::invalid_argument(problem);
}

void need_image(const artiocv_image *image) { need(image && !image->color.empty(), "The image is empty."); }

int size_of(int radius) {
  need(radius >= 1 && radius <= 1000, "The radius has to be from 1 to 1000.");
  return 2 * radius + 1;
}

int channels_of(int format) {
  switch (format) {
    case ARTIOCV_FORMAT_GRAY: return 1;
    case ARTIOCV_FORMAT_BGR: return 3;
    case ARTIOCV_FORMAT_BGRA:
    case ARTIOCV_FORMAT_BGRX: return 4;
    default: throw std::invalid_argument("The format of the pixels is not known.");
  }
}

cv::Mat gray_of(const artiocv_image &image) {
  if (image.color.channels() == 1) return image.color;
  cv::Mat gray;
  cv::cvtColor(image.color, gray, cv::COLOR_BGR2GRAY);
  return gray;
}

/* Runs a filter that mixes pixels. The color of transparent pixels must not get into the others, so with alpha the
   filter gets the color multiplied with it. */
template <typename Filter>
void mix(artiocv_image &image, Filter filter) {
  if (image.alpha.empty()) {
    cv::Mat result;
    filter(image.color, result);
    image.color = result;
    return;
  }
  std::vector<cv::Mat> planes;
  cv::split(image.color, planes);
  cv::Mat alpha;
  image.alpha.convertTo(alpha, CV_32F, 1 / 255.0);
  for (cv::Mat &plane : planes) {
    plane.convertTo(plane, CV_32F);
    cv::multiply(plane, alpha, plane);
  }
  planes.push_back(alpha);
  cv::Mat all, result;
  cv::merge(planes, all);
  filter(all, result);
  cv::split(result, planes);
  alpha = planes.back();
  planes.pop_back();
  cv::Mat divisor = cv::max(alpha, 1e-6);
  for (cv::Mat &plane : planes) {
    cv::divide(plane, divisor, plane);
    plane.convertTo(plane, CV_8U);
  }
  cv::merge(planes, image.color);
  alpha.convertTo(image.alpha, CV_8U, 255);
}

using Code = artiocv_codes::Code;

template <typename Detector>
std::vector<Code> find_with(const Detector &detector, const cv::Mat &gray) {
  std::vector<cv::Point2f> corners;
  std::vector<std::string> texts;
  std::vector<Code> codes;
  if (!detector.detectMulti(gray, corners)) return codes;
  detector.decodeMulti(gray, corners, texts);
  texts.resize(corners.size() / 4);
  for (size_t i = 0; i < texts.size(); i++)
    codes.push_back({{corners.begin() + 4 * i, corners.begin() + 4 * i + 4}, texts[i]});
  return codes;
}

/* Looks at a code alone and in other sizes. Many that are small or blurred can be read then. */
template <typename Detector>
bool read_closer(const Detector &detector, const cv::Mat &gray, Code &code) {
  float left = code.corners[0].x, right = left, top = code.corners[0].y, bottom = top;
  for (const cv::Point2f &corner : code.corners) {
    left = std::min(left, corner.x);
    right = std::max(right, corner.x);
    top = std::min(top, corner.y);
    bottom = std::max(bottom, corner.y);
  }
  const float margin = std::max(right - left, bottom - top) / 4 + 4;
  const cv::Rect part = cv::Rect(cvFloor(left - margin), cvFloor(top - margin), cvCeil(right - left + 2 * margin),
                                 cvCeil(bottom - top + 2 * margin)) &
                        cv::Rect(0, 0, gray.cols, gray.rows);
  const int longest = std::max(part.width, part.height);
  for (const double factor : {2.0, 1.0, 3.0, 0.5}) {
    if (longest * factor > 2000 || std::min(part.width, part.height) * factor < 20) continue;
    cv::Mat resized;
    cv::resize(gray(part), resized, cv::Size(), factor, factor, factor < 1 ? cv::INTER_AREA : cv::INTER_CUBIC);
    for (const Code &found : find_with(detector, resized)) {
      if (found.text.empty()) continue;
      code = found;
      for (cv::Point2f &corner : code.corners)
        corner = corner / factor + cv::Point2f(static_cast<float>(part.x), static_cast<float>(part.y));
      return true;
    }
  }
  return false;
}

bool same_place(const Code &a, const Code &b) {
  const cv::Point2f way = (a.corners[0] + a.corners[2] - b.corners[0] - b.corners[2]) / 2;
  const cv::Point2f size = a.corners[2] - a.corners[0];
  return std::hypot(way.x, way.y) < std::hypot(size.x, size.y) / 4;
}

bool is_utf8(const std::string &text) {
  size_t i = 0;
  while (i < text.size()) {
    const unsigned char first = text[i++];
    int more = first < 0x80 ? 0 : first >= 0xC2 && first < 0xE0 ? 1 : first >> 4 == 0xE ? 2 :
               first >> 3 == 0x1E ? 3 : -1;
    if (more < 0) return false;
    for (; more > 0; more--)
      if (i >= text.size() || (static_cast<unsigned char>(text[i++]) & 0xC0) != 0x80) return false;
  }
  return true;
}

}  // namespace

int artiocv_interface(void) { return ARTIOCV_INTERFACE; }

const char *artiocv_opencv_version(void) { return CV_VERSION; }

const char *artiocv_build_information(void) {
  return guarded("", [] { return cv::getBuildInformation().c_str(); });
}

const char *artiocv_last_error(void) { return last_error.c_str(); }

artiocv_image *artiocv_image_load(const uint8_t *pixels, int width, int height, int64_t stride, int format) {
  return guarded(static_cast<artiocv_image *>(nullptr), [&] {
    need(pixels && width > 0 && height > 0, "The image is empty.");
    const int channels = channels_of(format);
    need(stride >= static_cast<int64_t>(width) * channels, "The rows overlap.");
    const cv::Mat source(height, width, CV_8UC(channels), const_cast<uint8_t *>(pixels), static_cast<size_t>(stride));
    auto image = std::make_unique<artiocv_image>();
    if (channels == 4)
      cv::cvtColor(source, image->color, cv::COLOR_BGRA2BGR);
    else
      source.copyTo(image->color);
    if (format == ARTIOCV_FORMAT_BGRA) {
      cv::extractChannel(source, image->alpha, 3);
      double lowest;
      cv::minMaxLoc(image->alpha, &lowest);
      if (lowest == 255) image->alpha.release();
    }
    return image.release();
  });
}

artiocv_image *artiocv_image_copy(const artiocv_image *image) {
  return guarded(static_cast<artiocv_image *>(nullptr), [&] {
    need_image(image);
    auto copy = std::make_unique<artiocv_image>();
    copy->color = image->color.clone();
    copy->alpha = image->alpha.clone();
    return copy.release();
  });
}

void artiocv_image_free(artiocv_image *image) { delete image; }
int artiocv_image_width(const artiocv_image *image) { return image ? image->color.cols : 0; }
int artiocv_image_height(const artiocv_image *image) { return image ? image->color.rows : 0; }
int artiocv_image_is_gray(const artiocv_image *image) { return image && image->color.channels() == 1; }
int artiocv_image_has_alpha(const artiocv_image *image) { return image && !image->alpha.empty(); }

int artiocv_image_store(const artiocv_image *image, uint8_t *pixels, int64_t stride, int format) {
  return run([&] {
    need_image(image);
    need(pixels != nullptr, "There is no place for the pixels.");
    const int channels = channels_of(format);
    const cv::Mat &color = image->color;
    need(stride >= static_cast<int64_t>(color.cols) * channels, "The rows overlap.");
    cv::Mat target(color.rows, color.cols, CV_8UC(channels), pixels, static_cast<size_t>(stride));
    const bool gray = color.channels() == 1;
    if (channels == 1)
      gray_of(*image).copyTo(target);
    else if (channels == 3 && gray)
      cv::cvtColor(color, target, cv::COLOR_GRAY2BGR);
    else if (channels == 3)
      color.copyTo(target);
    else {
      cv::cvtColor(color, target, gray ? cv::COLOR_GRAY2BGRA : cv::COLOR_BGR2BGRA);
      if (format == ARTIOCV_FORMAT_BGRA && !image->alpha.empty()) cv::insertChannel(image->alpha, target, 3);
    }
    need(target.data == pixels, "The pixels went to another place.");
  });
}

int artiocv_gray(artiocv_image *image) {
  return run([&] {
    need_image(image);
    image->color = gray_of(*image);
  });
}

int artiocv_invert(artiocv_image *image) {
  return run([&] {
    need_image(image);
    cv::bitwise_not(image->color, image->color);
  });
}

int artiocv_adjust(artiocv_image *image, double brightness, double contrast, double saturation) {
  return run([&] {
    need_image(image);
    need(std::isfinite(brightness) && std::isfinite(contrast) && std::isfinite(saturation) && contrast >= 0 &&
             saturation >= 0,
         "Contrast and saturation cannot be negative.");
    if (saturation != 1 && image->color.channels() == 3) {
      cv::Mat gray;
      cv::cvtColor(image->color, gray, cv::COLOR_BGR2GRAY);
      cv::cvtColor(gray, gray, cv::COLOR_GRAY2BGR);
      cv::addWeighted(image->color, saturation, gray, 1 - saturation, 0, image->color);
    }
    /* The contrast turns around the middle gray. */
    image->color.convertTo(image->color, -1, contrast, brightness + 127.5 * (1 - contrast));
  });
}

int artiocv_blur(artiocv_image *image, int kind, int radius) {
  return run([&] {
    need_image(image);
    const int size = size_of(radius);
    cv::Mat result;
    switch (kind) {
      case ARTIOCV_BLUR_BOX:
        mix(*image, [&](const cv::Mat &from, cv::Mat &to) { cv::blur(from, to, cv::Size(size, size)); });
        return;
      case ARTIOCV_BLUR_GAUSSIAN:
        mix(*image, [&](const cv::Mat &from, cv::Mat &to) { cv::GaussianBlur(from, to, cv::Size(size, size), 0); });
        return;
      case ARTIOCV_BLUR_MEDIAN:
        need(radius <= 127, "The radius has to be from 1 to 127 for this filter.");
        cv::medianBlur(image->color, result, size);
        break;
      case ARTIOCV_BLUR_KEEP_EDGES:
        need(radius <= 50, "The radius has to be from 1 to 50 for this filter.");
        cv::bilateralFilter(image->color, result, size, 50, radius);
        break;
      default:
        need(false, "This kind of blur is not known.");
    }
    image->color = result;
  });
}

int artiocv_sharpen(artiocv_image *image, int radius, double amount) {
  return run([&] {
    need_image(image);
    const int size = size_of(radius);
    need(amount >= 0 && amount <= 100, "The amount has to be from 0 to 100.");
    cv::Mat blurred;
    cv::GaussianBlur(image->color, blurred, cv::Size(size, size), 0);
    cv::addWeighted(image->color, 1 + amount, blurred, -amount, 0, image->color);
  });
}

int artiocv_edges(artiocv_image *image, double low, double high) {
  return run([&] {
    need_image(image);
    need(low >= 0 && high >= low, "The upper limit has to be above the lower one.");
    cv::Mat result;
    cv::Canny(gray_of(*image), result, low, high);
    image->color = result;
  });
}

int artiocv_threshold(artiocv_image *image, double level, double *used) {
  return run([&] {
    need_image(image);
    cv::Mat result;
    const int kind = cv::THRESH_BINARY | (level < 0 ? cv::THRESH_OTSU : 0);
    const double found = cv::threshold(gray_of(*image), result, level < 0 ? 0 : level, 255, kind);
    image->color = result;
    if (used) *used = found;
  });
}

int artiocv_adaptive_threshold(artiocv_image *image, int radius, double offset) {
  return run([&] {
    need_image(image);
    const int size = size_of(radius);
    cv::Mat result;
    cv::adaptiveThreshold(gray_of(*image), result, 255, cv::ADAPTIVE_THRESH_MEAN_C, cv::THRESH_BINARY, size, offset);
    image->color = result;
  });
}

int artiocv_morph(artiocv_image *image, int kind, int radius) {
  return run([&] {
    need_image(image);
    const int size = size_of(radius);
    static const int operations[] = {cv::MORPH_ERODE, cv::MORPH_DILATE, cv::MORPH_OPEN, cv::MORPH_CLOSE};
    need(kind >= 0 && kind < 4, "This kind of filter is not known.");
    cv::Mat result;
    cv::morphologyEx(image->color, result, operations[kind],
                     cv::getStructuringElement(cv::MORPH_RECT, cv::Size(size, size)));
    image->color = result;
  });
}

int artiocv_equalize(artiocv_image *image, double limit) {
  return run([&] {
    need_image(image);
    need(limit > 0, "The limit has to be above 0.");
    const cv::Ptr<cv::CLAHE> filter = cv::createCLAHE(limit, cv::Size(8, 8));
    cv::Mat result;
    if (image->color.channels() == 1) {
      filter->apply(image->color, result);
    } else {
      /* Only the lightness, so that the colors stay */
      std::vector<cv::Mat> planes;
      cv::cvtColor(image->color, result, cv::COLOR_BGR2Lab);
      cv::split(result, planes);
      filter->apply(planes[0], planes[0]);
      cv::merge(planes, result);
      cv::cvtColor(result, result, cv::COLOR_Lab2BGR);
    }
    image->color = result;
  });
}

int artiocv_resize(artiocv_image *image, int width, int height) {
  return run([&] {
    need_image(image);
    need(width > 0 && height > 0, "The size has to be above 0.");
    if (width == image->color.cols && height == image->color.rows) return;
    const bool smaller = width <= image->color.cols && height <= image->color.rows;
    mix(*image, [&](const cv::Mat &from, cv::Mat &to) {
      cv::resize(from, to, cv::Size(width, height), 0, 0, smaller ? cv::INTER_AREA : cv::INTER_LINEAR);
    });
  });
}

int artiocv_turn(artiocv_image *image, int kind) {
  return run([&] {
    need_image(image);
    need(kind >= ARTIOCV_FLIP_VERTICAL && kind <= ARTIOCV_ROTATE_LEFT, "This kind of turn is not known.");
    for (cv::Mat *plane : {&image->color, &image->alpha}) {
      if (plane->empty()) continue;
      cv::Mat result;
      switch (kind) {
        case ARTIOCV_FLIP_VERTICAL: cv::flip(*plane, result, 0); break;
        case ARTIOCV_FLIP_HORIZONTAL: cv::flip(*plane, result, 1); break;
        case ARTIOCV_ROTATE_180: cv::rotate(*plane, result, cv::ROTATE_180); break;
        case ARTIOCV_ROTATE_RIGHT: cv::rotate(*plane, result, cv::ROTATE_90_CLOCKWISE); break;
        default: cv::rotate(*plane, result, cv::ROTATE_90_COUNTERCLOCKWISE);
      }
      *plane = result;
    }
  });
}

int artiocv_crop(artiocv_image *image, int x, int y, int width, int height) {
  return run([&] {
    need_image(image);
    need(x >= 0 && y >= 0 && width > 0 && height > 0 && width <= image->color.cols - x &&
             height <= image->color.rows - y,
         "The part is not inside the image.");
    const cv::Rect part(x, y, width, height);
    image->color = image->color(part).clone();
    if (!image->alpha.empty()) image->alpha = image->alpha(part).clone();
  });
}

artiocv_codes *artiocv_qr_find(const artiocv_image *image) {
  return guarded(static_cast<artiocv_codes *>(nullptr), [&] {
    need_image(image);
    const cv::Mat gray = gray_of(*image);
    /* The one with the markers finds many more codes. Each reads some that the other cannot read. */
    const cv::QRCodeDetectorAruco finder;
    const cv::QRCodeDetector other;
    auto codes = std::make_unique<artiocv_codes>();
    for (Code &code : find_with(finder, gray)) {
      if (code.text.empty() && !read_closer(finder, gray, code)) read_closer(other, gray, code);
      bool known = false;
      for (const Code &before : codes->all) known = known || (before.text == code.text && same_place(before, code));
      if (!known) codes->all.push_back(code);
    }
    return codes.release();
  });
}

void artiocv_codes_free(artiocv_codes *codes) { delete codes; }
int artiocv_codes_count(const artiocv_codes *codes) { return codes ? static_cast<int>(codes->all.size()) : 0; }

int artiocv_codes_corners(const artiocv_codes *codes, int index, float *corners) {
  return run([&] {
    need(corners && index >= 0 && index < artiocv_codes_count(codes), "There is no such code.");
    for (const cv::Point2f &corner : codes->all[index].corners) {
      *corners++ = corner.x;
      *corners++ = corner.y;
    }
  });
}

const char *artiocv_codes_text(const artiocv_codes *codes, int index, int *size, int *utf8) {
  if (index < 0 || index >= artiocv_codes_count(codes)) return nullptr;
  const std::string &text = codes->all[index].text;
  if (size) *size = static_cast<int>(text.size());
  if (utf8) *utf8 = is_utf8(text);
  return text.data();
}
