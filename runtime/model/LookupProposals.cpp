// Adapted from Sparrow (https://github.com/YanTianlong-01/sparrow), Apache-2.0.
// PM1 change-tracking copy drafting, inspired by 0xbyt4/permalloy src/copy.zig (MIT).
#include "model/LookupProposals.hpp"

#include <algorithm>
#include <bit>
#include <cmath>
#include <cstdlib>
#include <stdexcept>

namespace splash::model {
namespace {

// Slots, 2 KB a request.
constexpr size_t kInitialSlots = 256;

// Sparrow (PM1, inspired by 0xbyt4/permalloy src/copy.zig): default ON (level 2: edit bridging + substitution learning).
// Override via SPLASH_COPY_TRACK=0 (stock lookup), 1 (bridge edits only), or 2 (bridge + substitutions).
uint32_t copyTrackLevel() noexcept {
  static const uint32_t level = [] {
    if (const char *v = std::getenv("SPLASH_COPY_TRACK"); v && v[0]) {
      const long parsed = std::strtol(v, nullptr, 10);
      if (parsed >= 0 && parsed <= 2) return static_cast<uint32_t>(parsed);
    }
    return 2u;
  }();
  return level;
}

uint32_t absDiff(uint32_t a, uint32_t b) noexcept { return a > b ? a - b : b - a; }

} // namespace

LookupIndex::LookupIndex() : nodes_(1), table_(kInitialSlots) {}

// The root takes the minimum match in one step. Every token of the key is verified, as hashes collide.
size_t LookupIndex::locate(uint32_t parent, uint32_t pos) const noexcept {
  static_assert(kMinimumMatch == 3);
  const auto depth = nodes_[parent].depth;
  const uint32_t token = tokens_[pos - depth];
  uint64_t key = (uint64_t{parent} << 32) | token;
  if (!parent) {
    key ^= uint64_t{tokens_[pos - 1]} * 0xbf58476d1ce4e5b9ULL;
    key ^= uint64_t{tokens_[pos - 2]} * 0x94d049bb133111ebULL;
  }
  key = (key ^ (key >> 30)) * 0xbf58476d1ce4e5b9ULL;
  key = (key ^ (key >> 27)) * 0x94d049bb133111ebULL;
  const size_t mask = table_.size() - 1;
  for (size_t at = (key ^ (key >> 31)) & mask;; at = (at + 1) & mask) {
    const Edge e = table_[at];
    if (!e.child)
      return at;
    if (e.parent != parent)
      continue;
    const uint32_t prev = latest(e.child);
    if (tokens_[prev - depth] == token &&
        (parent || (tokens_[prev - 1] == tokens_[pos - 1] && tokens_[prev - 2] == tokens_[pos - 2])))
      return at;
  }
}

void LookupIndex::grow() {
  std::vector<Edge> old(table_.size() * 2);
  table_.swap(old);
  for (auto e : old)
    if (e.child)
      table_[locate(e.parent, latest(e.child))] = e;
}

void LookupIndex::extend(uint32_t pos) {
  // A token adds at most one table entry.
  if ((occupied_ + 1) * 4 > table_.size() * 3)
    grow();
  match_ = {};
  uint32_t parent = 0;
  for (;;) {
    auto &node = nodes_[parent];
    const uint32_t token = tokens_[pos - node.depth];
    uint32_t *link = nullptr;
    if (parent && node.first.token == token)
      link = &node.first.child;
    else if (parent && node.second.token == token)
      link = &node.second.child;
    else {
      auto &edge = table_[locate(parent, pos)];
      if (!edge.child) {
        edge = {parent, kLeaf | pos};
        ++occupied_;
        return;
      }
      link = &edge.child;
    }
    const uint32_t child = *link;
    const uint32_t old = latest(child);
    const uint32_t depth = child & kLeaf ? std::min(kLongestMatch, old + 1) : nodes_[child].depth;
    uint32_t common = parent ? node.depth + 1 : kMinimumMatch;
    while (common < depth && tokens_[pos - common] == tokens_[old - common])
      ++common;
    // The latest end under this edge wins a tie; descending can only improve the match.
    match_ = {common, old};
    if ((child & kLeaf) && common == depth) {
      // The newer leaf wins every match the old one could.
      *link = kLeaf | pos;
      return;
    }
    if (common < depth) {
      // Replace the link before push_back can invalidate it.
      *link = static_cast<uint32_t>(nodes_.size());
      nodes_.push_back({common, pos, {tokens_[old - common], child}, {tokens_[pos - common], kLeaf | pos}});
      return;
    }
    nodes_[child].end = pos;
    parent = child;
  }
}

bool LookupIndex::CopyTrack::hasAt(std::span<const uint32_t> ids, uint32_t pos, const uint32_t *pat,
                                   uint32_t patLen) const noexcept {
  if (uint64_t{pos} + patLen > ids.size()) return false;
  for (uint32_t k = 0; k < patLen; ++k)
    if (ids[pos + k] != pat[k]) return false;
  return true;
}

const LookupIndex::CopyChange *LookupIndex::CopyTrack::changeAt(std::span<const uint32_t> ids,
                                                                uint32_t pos) const noexcept {
  for (const CopyChange &c : changes)
    if (c.holds() && hasAt(ids, pos, c.oldTokens.data(), c.oldLen)) return &c;
  return nullptr;
}

void LookupIndex::CopyTrack::closeChange(uint32_t k) noexcept {
  CopyChange &c = changes[k];
  ++c.made;
  from += c.oldLen;
  ++run;
  ++since;
  hasOpen = false;
}

void LookupIndex::CopyTrack::keepChange(std::span<const uint32_t> ids, uint32_t oldLen, uint32_t began,
                                        uint32_t newLen) noexcept {
  if (oldLen == 0 || oldLen > changes[0].oldTokens.size() || newLen > changes[0].newTokens.size()) return;
  if (uint64_t{from} + oldLen > ids.size() || uint64_t{began} + newLen > ids.size()) return;
  CopyChange c{};
  c.oldLen = oldLen;
  c.newLen = newLen;
  c.made = 1;
  for (uint32_t k = 0; k < oldLen; ++k) c.oldTokens[k] = ids[from + k];
  for (uint32_t k = 0; k < newLen; ++k) c.newTokens[k] = ids[began + k];
  const uint32_t scanStart = began > run ? began - run : 0u;
  for (uint32_t s = scanStart; s < began; ++s)
    if (s + oldLen <= began && hasAt(ids, s, c.oldTokens.data(), oldLen)) ++c.kept;
  CopyChange *slot = &changes[0];
  for (CopyChange &have : changes) {
    if (have.oldLen == c.oldLen &&
        std::equal(have.oldTokens.begin(), have.oldTokens.begin() + have.oldLen, c.oldTokens.begin())) {
      slot = &have;
      break;
    }
    if (have.made < slot->made) slot = &have;
  }
  *slot = c;
}

void LookupIndex::CopyTrack::bridge(std::span<const uint32_t> ids, uint32_t idx, uint32_t level) noexcept {
  const uint32_t began = broke;
  const uint32_t delta = idx + 1 - began;
  if (delta > kWindow) {
    from = 0;
    hasBroke = false;
    return;
  }
  const uint32_t even = from + delta - 1;
  back = 0;
  const uint32_t limit = std::min(from + kWindow, began);
  for (uint32_t q = from; q < limit; ++q) {
    uint32_t n = 0;
    while (n < delta && q >= from + n && ids[q - n] == ids[idx - n]) ++n;
    if (n == 0 || n < back) continue;
    if (n > back || absDiff(q, even) < absDiff(behind - 1, even)) {
      back = n;
      behind = q + 1;
    }
  }
  if (back < kSure) return;
  if (level >= 2 && behind >= back + from && idx + 1 >= back + began)
    keepChange(ids, behind - back - from, began, idx + 1 - back - began);
  from = behind;
  run += back;
  since = back;
  hasBroke = false;
}

void LookupIndex::CopyTrack::takeToken(std::span<const uint32_t> ids, uint32_t idx, uint32_t level) noexcept {
  if (from == 0) return;
  if (hasBroke) {
    bridge(ids, idx, level);
    return;
  }
  const uint32_t id = ids[idx];
  if (hasOpen) {
    CopyChange &c = changes[openIdx];
    if (openPos < c.newLen && id == c.newTokens[openPos]) {
      ++openPos;
      if (openPos == c.newLen) closeChange(openIdx);
      return;
    }
    hasOpen = false;
    hasBroke = true;
    broke = idx - openPos;
    bridge(ids, idx, level);
    return;
  }
  const bool asIs = from < ids.size() && id == ids[from];
  for (uint32_t k = 0; k < changes.size(); ++k) {
    CopyChange &c = changes[k];
    if (c.oldLen == 0 || !hasAt(ids, from, c.oldTokens.data(), c.oldLen)) continue;
    if (asIs) {
      ++c.kept;
    } else if (c.newLen != 0 && id == c.newTokens[0]) {
      hasOpen = true;
      openIdx = k;
      openPos = 1;
      if (c.newLen == 1) closeChange(k);
      return;
    } else if (c.newLen == 0 && from + c.oldLen < idx && id == ids[from + c.oldLen]) {
      closeChange(k);
      ++from;
      return;
    }
  }
  if (asIs) {
    ++from;
    ++run;
    ++since;
    return;
  }
  if (since < 2 * kSure) run = since;
  hasBroke = true;
  broke = idx;
  bridge(ids, idx, level);
}

uint32_t LookupIndex::CopyTrack::fillDraft(std::span<const uint32_t> ids, uint32_t startFrom,
                                           uint32_t maxLen) noexcept {
  uint32_t n = 0;
  uint32_t s = startFrom;
  const uint32_t limit = std::min(maxLen, kMaxDraft);
  if (hasOpen) {
    const CopyChange &c = changes[openIdx];
    for (uint32_t p = openPos; p < c.newLen && n < limit; ++p) draftOut[n++] = c.newTokens[p];
    s += c.oldLen;
  }
  while (n < limit && s < ids.size()) {
    if (const CopyChange *c = changeAt(ids, s)) {
      for (uint32_t p = 0; p < c->newLen && n < limit; ++p) draftOut[n++] = c->newTokens[p];
      s += c->oldLen;
      continue;
    }
    draftOut[n++] = ids[s++];
  }
  return n;
}

void LookupIndex::CopyTrack::update(std::span<const uint32_t> ids, Match trieMatch, uint32_t level) noexcept {
  const auto total = static_cast<uint32_t>(ids.size());
  if (upto > total) reset();
  for (uint32_t i = upto; i < total; ++i) takeToken(ids, i, level);
  upto = total;
  if (trieMatch.length > 0 && trieMatch.end + 1 < total &&
      (from == 0 || hasBroke || trieMatch.length > run)) {
    from = trieMatch.end + 1;
    run = trieMatch.length;
    since = trieMatch.length;
    hasBroke = false;
    hasOpen = false;
  }
  active = false;
  draftLen = 0;
  if (from == 0) return;
  uint32_t startFrom = from;
  if (hasBroke) {
    const uint32_t delta = total - broke;
    if (back == 0 && delta > kGuessSpan) return;
    startFrom = back != 0 ? behind : from + delta;
  }
  if (startFrom >= total) return;
  draftLen = fillDraft(ids, startFrom, kMaxDraft);
  active = draftLen > 0;
}

void LookupIndex::append(std::span<const uint32_t> tokens, bool trackCopy) {
  if (tokens.size() > kLeaf - tokens_.size())
    throw std::length_error("a lookup index holds at most 2^31 tokens");
  const auto begin = static_cast<uint32_t>(tokens_.size());
  tokens_.insert(tokens_.end(), tokens.begin(), tokens.end());
  for (uint32_t pos = std::max(begin, kMinimumMatch - 1); pos < tokens_.size(); ++pos)
    extend(pos);
  const uint32_t level = copyTrackLevel();
  if (!level) {
    track_.active = false;
    return;
  }
  if (!trackCopy) {
    // Prompt chunk append: fast-forward cursor without running edit tracker over prompt text.
    track_.upto = static_cast<uint32_t>(tokens_.size());
    track_.active = false;
    return;
  }
  track_.update(tokens_, match_, level);
  if (track_.active) {
    // Effective confidence length: full bridged run when settled, conservative length while bridging.
    uint32_t effLen = kMinimumMatch;
    if (!track_.hasBroke)
      effLen = std::min(kLongestMatch, std::max(kMinimumMatch, track_.run));
    else if (track_.back >= 2)
      effLen = 8u;
    else
      effLen = kMinimumMatch;
    match_ = {effLen, track_.from > 0 ? track_.from - 1 : 0u};
  }
}

std::span<const uint32_t> LookupIndex::proposals(uint32_t count) const noexcept {
  if (track_.active)
    return std::span<const uint32_t>(track_.draftOut.data(), std::min<uint32_t>(count, track_.draftLen));
  if (!match_.length)
    return {};
  const size_t begin = size_t{match_.end} + 1;
  return std::span(tokens_).subspan(begin, std::min<size_t>(count, tokens_.size() - begin));
}

uint32_t LookupAcceptance::lengthBucket(uint32_t length) {
  if (length < LookupIndex::kMinimumMatch)
    throw std::invalid_argument("invalid lookup match length");
  return std::min(static_cast<uint32_t>(std::bit_width(length)) - 2, kLengthBuckets - 1);
}

uint32_t LookupAcceptance::depthBucket(uint32_t depth) noexcept {
  return std::min(static_cast<uint32_t>(std::bit_width(depth)), kDepthBuckets - 1);
}

float LookupAcceptance::rate(bool samples, uint32_t length, uint32_t depth, LookupAgreement agreement) const {
  const uint32_t l = lengthBucket(length), d = depthBucket(depth);
  const auto a = static_cast<uint32_t>(agreement);
  const Count &count = counts_[samples][l][d][a];
  return static_cast<float>((count.accepted + kPriorLabels * kPrior[l][d][a]) / (count.labels + kPriorLabels));
}

std::vector<float> LookupAcceptance::chances(bool samples, uint32_t length, uint32_t tokens) const {
  std::vector<float> chances;
  float chance = 1.0F;
  for (uint32_t depth = 0; depth < tokens; ++depth)
    chances.push_back(chance *= rate(samples, length, depth, LookupAgreement::Unknown));
  return chances;
}

bool LookupAcceptance::needsDraft(std::span<const float> chances, uint32_t rows) {
  const uint32_t tokens = std::max(rows, 2U) - 1;
  return chances.size() < tokens || chances[tokens - 1] < kSure;
}

void LookupAcceptance::observe(bool samples, uint32_t length, std::span<const LookupAgreement> verified,
                               uint32_t accepted) {
  const uint32_t l = lengthBucket(length);
  if (accepted > verified.size())
    throw std::invalid_argument("invalid lookup outcome");
  const size_t labels = std::min<size_t>(accepted + 1, verified.size());
  const double decay = std::exp2(-static_cast<double>(labels) / kHalfLife);
  Counts &counts = counts_[samples];
  for (auto &depths : counts)
    for (auto &agreements : depths)
      for (Count &count : agreements) {
        count.accepted *= decay;
        count.labels *= decay;
      }
  for (uint32_t depth = 0; depth < labels; ++depth) {
    auto &cells = counts[l][depthBucket(depth)];
    const double label = depth < accepted ? 1.0 : 0.0;
    const auto add = [&](LookupAgreement agreement) {
      Count &count = cells[static_cast<uint32_t>(agreement)];
      count.accepted += label;
      count.labels += 1.0;
    };
    add(verified[depth]);
    if (verified[depth] != LookupAgreement::Unknown)
      add(LookupAgreement::Unknown);
  }
}

LookupAgreement lookupAgreement(uint32_t token, uint32_t depth, std::span<const uint32_t> candidates) {
  constexpr uint32_t kCandidates = SPLASH_DRAFT_CANDIDATES;
  if ((uint64_t{depth} + 1) * kCandidates > candidates.size())
    return LookupAgreement::Unknown;
  const std::span<const uint32_t> at = candidates.subspan(uint64_t{depth} * kCandidates, kCandidates);
  if (at.front() == token)
    return LookupAgreement::Top;
  return std::ranges::find(at, token) != at.end() ? LookupAgreement::Candidate : LookupAgreement::Absent;
}

LookupOutcome lookupOutcome(std::span<const uint32_t> chain, std::span<const uint32_t> treeTokens,
                            std::span<const ops::TreeRow> tree, uint32_t verifyRows, std::span<const uint32_t> retained,
                            std::span<const uint32_t> candidates) {
  if (verifyRows > treeTokens.size() || verifyRows > tree.size())
    throw std::invalid_argument("invalid lookup outcome tree");
  LookupOutcome outcome;
  uint32_t row = 0;
  for (uint32_t depth = 0; depth < chain.size() && depth < retained.size(); ++depth) {
    uint32_t child = 0;
    for (uint32_t at = row + 1; at < verifyRows && !child; ++at)
      child = tree[at].parent == row && treeTokens[at] == chain[depth] ? at : 0;
    if (!child)
      break;
    outcome.verified.push_back(lookupAgreement(chain[depth], depth, candidates));
    if (retained[depth] != chain[depth])
      break;
    ++outcome.accepted;
    row = child;
  }
  return outcome;
}

} // namespace splash::model
