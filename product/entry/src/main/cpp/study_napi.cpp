#include <cstddef>
#include <cstdint>
#include "napi/native_api.h"

struct ScoreSummary {
    double credits;
    double weightedGpa;
};

extern "C" ScoreSummary aust_summarize(const double *pairs, size_t length);
extern "C" bool aust_room_windows(uint16_t *cells, size_t length, size_t periods);

namespace {
template <typename T>
bool ReadArray(napi_env env, napi_value value, napi_typedarray_type expected, T *&data, size_t &length)
{
    napi_typedarray_type type;
    size_t byteLength = 0;
    void *buffer = nullptr;
    // HarmonyOS 的 napi_get_typedarray_info 返回字节数，Rust 切片需要元素数。
    if (napi_get_typedarray_info(env, value, &type, &byteLength, &buffer, nullptr, nullptr) != napi_ok ||
        type != expected || byteLength % sizeof(T) != 0 || (byteLength != 0 && buffer == nullptr)) {
        return false;
    }
    data = static_cast<T *>(buffer);
    length = byteLength / sizeof(T);
    return true;
}

napi_value SummarizeScores(napi_env env, napi_callback_info info)
{
    napi_value arg;
    size_t argc = 1;
    double *data = nullptr;
    size_t length = 0;
    if (napi_get_cb_info(env, info, &argc, &arg, nullptr, nullptr) != napi_ok || argc != 1 ||
        !ReadArray(env, arg, napi_float64_array, data, length) || length % 2 != 0) {
        napi_throw_type_error(env, nullptr, "Expected pairs of credits and grade points");
        return nullptr;
    }

    const auto summary = aust_summarize(data, length);
    napi_value result, credits, gpa;
    if (napi_create_object(env, &result) != napi_ok ||
        napi_create_double(env, summary.credits, &credits) != napi_ok ||
        napi_create_double(env, summary.weightedGpa, &gpa) != napi_ok ||
        napi_set_named_property(env, result, "credits", credits) != napi_ok ||
        napi_set_named_property(env, result, "weightedGpa", gpa) != napi_ok) {
        napi_throw_error(env, nullptr, "Could not create score summary");
        return nullptr;
    }
    return result;
}

napi_value ComputeRoomWindows(napi_env env, napi_callback_info info)
{
    napi_value args[2];
    size_t argc = 2;
    uint16_t *data = nullptr;
    size_t length = 0;
    uint32_t periods = 0;
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc != 2 ||
        napi_get_value_uint32(env, args[1], &periods) != napi_ok ||
        !ReadArray(env, args[0], napi_uint16_array, data, length) ||
        !aust_room_windows(data, length, periods)) {
        napi_throw_type_error(env, nullptr, "Expected a rectangular room occupancy matrix");
        return nullptr;
    }
    napi_value result;
    napi_get_undefined(env, &result);
    return result;
}

napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor methods[] = {
        {"summarizeScores", nullptr, SummarizeScores, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"computeRoomWindows", nullptr, ComputeRoomWindows, nullptr, nullptr, nullptr, napi_default, nullptr}
    };
    if (napi_define_properties(env, exports, 2, methods) != napi_ok) {
        return nullptr;
    }
    return exports;
}
} // namespace

NAPI_MODULE(auststudy, Init)
