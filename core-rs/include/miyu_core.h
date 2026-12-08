// API C del núcleo de MiyuCast en Rust (core-rs). Cadenas: puntero UTF-8 + longitud.
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct Matcher MiyuMatcher;
typedef struct Query MiyuQuery;
typedef struct Index MiyuIndex;

MiyuMatcher *miyu_matcher_new(void);
void miyu_matcher_free(MiyuMatcher *m);

MiyuQuery *miyu_query_new(const uint8_t *utf8, size_t len);
void miyu_query_free(MiyuQuery *q);
bool miyu_query_is_empty(const MiyuQuery *q);

MiyuIndex *miyu_index_new(size_t keys_hint, size_t bytes_hint);
void miyu_index_free(MiyuIndex *i);
void miyu_index_push(MiyuIndex *i, const uint8_t *utf8, size_t len, uint32_t group, float penalty);
size_t miyu_index_len(const MiyuIndex *i);

size_t miyu_index_search(const MiyuIndex *i, MiyuMatcher *m, const MiyuQuery *q, size_t k,
                         uint32_t *out_groups, float *out_scores, size_t *out_count);
size_t miyu_index_matches(const MiyuIndex *i, MiyuMatcher *m, const MiyuQuery *q,
                          uint32_t *out_groups, float *out_scores, size_t cap);
size_t miyu_index_topk_keys(const MiyuIndex *i, MiyuMatcher *m, const MiyuQuery *q, size_t k,
                            uint32_t *out_keys, size_t *out_count);
float miyu_index_score(const MiyuIndex *i, MiyuMatcher *m, const MiyuQuery *q, size_t key);
size_t miyu_index_positions(const MiyuIndex *i, MiyuMatcher *m, const MiyuQuery *q, size_t key,
                            uint32_t *out, size_t cap);
float miyu_score_str(MiyuMatcher *m, const MiyuQuery *q, const uint8_t *utf8, size_t len);

bool miyu_calc_eval(const uint8_t *utf8, size_t len, double *out);
size_t miyu_calc_format(double v, uint8_t *out, size_t cap);
