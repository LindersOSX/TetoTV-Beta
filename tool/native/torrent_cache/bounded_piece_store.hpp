// SPDX-License-Identifier: MIT
// TetoTV's temporary torrent cache. No torrent paths or full-video allocation.
#pragma once
#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <functional>
#include <limits>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>

namespace tetotv {
class bounded_piece_store {
public:
    static constexpr int block_bytes = 16384;
    bounded_piece_store(std::string const& path, int piece_bytes, int piece_count,
        std::int64_t capacity)
        : m_piece_bytes(piece_bytes)
    {
        if (piece_bytes < block_bytes || piece_bytes > 8 * 1024 * 1024
            || piece_count < 1 || piece_count > 131072
            || capacity < 64LL * 1024 * 1024 || capacity > 128LL * 1024 * 1024)
            throw std::invalid_argument("unsupported cache geometry");
        m_slots.resize(std::size_t(std::min<std::int64_t>(piece_count, capacity / piece_bytes)));
        for (auto& s : m_slots) s.blocks.resize((piece_bytes + block_bytes - 1) / block_bytes, false);
        m_file = std::fopen(path.c_str(), "w+b");
        if (!m_file) throw std::runtime_error("cache unavailable");
        // stdio must not retain a second, unbounded copy of cached video data.
        std::setvbuf(m_file, nullptr, _IONBF, 0);
    }
    bounded_piece_store(bounded_piece_store const&) = delete;
    bounded_piece_store& operator=(bounded_piece_store const&) = delete;
    ~bounded_piece_store() { if (m_file) std::fclose(m_file); }

    // Caller serializes access. Eviction must update the torrent's piece state
    // BEFORE reusing a slot. Live writes/hashes must never be evicted.
    bool write(int piece, int offset, char const* bytes, int length,
        std::function<bool(int)> const& evict)
    {
        if (piece < 0 || offset < 0 || length <= 0 || length > block_bytes
            || offset % block_bytes != 0 || offset > m_piece_bytes - length) return false;
        auto found = m_lookup.find(piece);
        std::size_t index;
        if (found != m_lookup.end()) index = found->second;
        else {
            index = m_slots.size();
            for (std::size_t i = 0; i < m_slots.size(); ++i)
                if (m_slots[i].piece < 0) { index = i; break; }
            if (index == m_slots.size()) {
                std::vector<std::size_t> lru(m_slots.size());
                for (std::size_t i = 0; i < lru.size(); ++i) lru[i] = i;
                std::sort(lru.begin(), lru.end(), [&](auto a, auto b) { return m_slots[a].age < m_slots[b].age; });
                for (auto i : lru) if (evict(m_slots[i].piece)) { index = i; break; }
            }
            if (index == m_slots.size()) return false;
            auto& s = m_slots[index];
            if (s.piece >= 0) m_lookup.erase(s.piece);
            s.piece = piece;
            std::fill(s.blocks.begin(), s.blocks.end(), false);
            m_lookup[piece] = index;
        }
        auto& s = m_slots[index];
        if (!seek(index, offset) || std::fwrite(bytes, 1, length, m_file) != std::size_t(length)) return false;
        s.blocks[std::size_t(offset / block_bytes)] = true;
        s.age = ++m_clock;
        return true;
    }

    bool read(int piece, int offset, char* bytes, int length) {
        auto found = m_lookup.find(piece);
        if (found == m_lookup.end() || offset < 0 || length <= 0 || offset > m_piece_bytes - length) return false;
        auto& s = m_slots[found->second];
        for (int block = offset / block_bytes; block <= (offset + length - 1) / block_bytes; ++block)
            if (!s.blocks[std::size_t(block)]) return false;
        if (!seek(found->second, offset) || std::fread(bytes, 1, length, m_file) != std::size_t(length)) return false;
        s.age = ++m_clock;
        return true;
    }
    void clear_piece(int piece) {
        auto found = m_lookup.find(piece);
        if (found == m_lookup.end()) return;
        m_slots[found->second].piece = -1;
        m_lookup.erase(found);
    }
    std::int64_t maximum_file_bytes() const { return std::int64_t(m_slots.size()) * m_piece_bytes; }
    std::size_t resident_pieces() const { return m_lookup.size(); }
private:
    struct slot { int piece = -1; std::uint64_t age = 0; std::vector<bool> blocks; };
    bool seek(std::size_t slot, int offset) {
        auto const at = std::int64_t(slot) * m_piece_bytes + offset;
#ifdef _WIN32
        return _fseeki64(m_file, at, SEEK_SET) == 0;
#else
        return fseeko(m_file, static_cast<off_t>(at), SEEK_SET) == 0;
#endif
    }
    int m_piece_bytes;
    std::FILE* m_file = nullptr;
    std::uint64_t m_clock = 0;
    std::vector<slot> m_slots;
    std::unordered_map<int, std::size_t> m_lookup;
};
}
