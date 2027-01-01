#ifndef AUST_STUDY_H
#define AUST_STUDY_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// ABI of product/entry/src/main/cpp/rust/src/lib.rs.
typedef struct {
    double credits;
    double weighted_gpa;
} AustScoreSummary;

AustScoreSummary aust_summarize(const double *pairs, size_t len);
bool aust_room_windows(uint16_t *cells, size_t len, size_t periods);

#endif
