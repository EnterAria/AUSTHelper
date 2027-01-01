use std::slice;

#[repr(C)]
#[derive(Debug)]
pub struct ScoreSummary {
    credits: f64,
    weighted_gpa: f64,
}

fn summarize(pairs: &[f64]) -> ScoreSummary {
    let mut credits = 0.0;
    let mut graded_credits = 0.0;
    let mut weighted_points = 0.0;
    let (courses, _) = pairs.as_chunks::<2>();
    for &[credit, points] in courses {
        if !credit.is_finite() || credit <= 0.0 {
            continue;
        }
        credits += credit;
        // 未发布绩点的课程只累计学分，已发布的零绩点也计入分母。
        if points.is_finite() && points >= 0.0 {
            weighted_points += points * credit;
            graded_credits += credit;
        }
    }
    let weighted_gpa = if graded_credits > 0.0 {
        weighted_points / graded_credits
    } else {
        f64::NAN
    };
    ScoreSummary {
        credits,
        weighted_gpa,
    }
}

// 从右向左一次求出每个起始节次能连续使用到的最后一节，0 表示不可用。
fn room_windows(cells: &mut [u16], periods: usize) {
    for room in cells.chunks_exact_mut(periods) {
        let mut end = 0;
        for (index, slot) in room.iter_mut().enumerate().rev() {
            if *slot != u16::from(b'0') {
                end = 0;
            } else if end == 0 {
                end = (index + 1) as u16;
            }
            *slot = end;
        }
    }
}

/// # Safety
/// The caller provides a readable, aligned Float64Array for the duration of this call.
#[no_mangle]
pub unsafe extern "C" fn aust_summarize(pairs: *const f64, len: usize) -> ScoreSummary {
    if pairs.is_null() || len == 0 {
        return summarize(&[]);
    }
    summarize(unsafe { slice::from_raw_parts(pairs, len) })
}

/// # Safety
/// The caller provides exclusive access to an aligned Uint16Array of len cells.
#[no_mangle]
pub unsafe extern "C" fn aust_room_windows(cells: *mut u16, len: usize, periods: usize) -> bool {
    if periods == 0 || periods > u16::MAX as usize || !len.is_multiple_of(periods) {
        return false;
    }
    if len == 0 {
        return true;
    }
    if cells.is_null() {
        return false;
    }
    room_windows(unsafe { slice::from_raw_parts_mut(cells, len) }, periods);
    true
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn zero_grade_counts_but_missing_grade_does_not() {
        let result = summarize(&[3.0, 4.0, 1.0, 0.0, 2.0, f64::NAN, 0.5, -1.0]);
        assert_eq!(result.credits, 6.5);
        assert_eq!(result.weighted_gpa, 3.0);
    }

    #[test]
    fn invalid_credits_never_contribute() {
        let result = summarize(&[-1.0, 4.0, f64::INFINITY, 1.0, 0.0, 3.5]);
        assert_eq!(result.credits, 0.0);
        assert!(result.weighted_gpa.is_nan());
        assert!(summarize(&[]).weighted_gpa.is_nan());
    }

    #[test]
    fn missing_and_unknown_periods_break_a_window() {
        let mut data: Vec<u16> = "00100?00".encode_utf16().collect();
        data.extend([0, 0]);
        room_windows(&mut data, 5);
        assert_eq!(data, [2, 2, 0, 5, 5, 0, 3, 3, 0, 0]);
    }

    #[test]
    fn all_ranges_match_the_occupancy_rule() {
        for mask in 0..256 {
            let bits = format!("{mask:08b}");
            let mut slots: Vec<u16> = bits.encode_utf16().collect();
            room_windows(&mut slots, 8);
            for (start, &available_through) in slots.iter().enumerate() {
                for end in start..8 {
                    let free = bits.as_bytes()[start..=end].iter().all(|&b| b == b'0');
                    assert_eq!(available_through as usize > end, free);
                }
            }
        }
    }

    #[test]
    fn malformed_matrix_is_untouched() {
        let mut cells = [48, 48, 48];
        for periods in [0, 2, 65536] {
            assert!(!unsafe { aust_room_windows(cells.as_mut_ptr(), cells.len(), periods) });
        }
        assert_eq!(cells, [48, 48, 48]);
    }
}
