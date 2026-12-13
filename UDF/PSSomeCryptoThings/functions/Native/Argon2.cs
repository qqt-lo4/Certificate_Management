// Native helper of PSSomeCryptoThings: Argon2d / Argon2i / Argon2id (RFC 9106, version 0x13) and
// BLAKE2b (RFC 7693). Used for PuTTY PPK v3 keys; memory-hard by design, out of reach of PowerShell.
namespace PSSomeCryptoThings.Native
{
    using System;

    public static class Argon2
    {
        static readonly ulong[] Iv = {
            0x6a09e667f3bcc908UL, 0xbb67ae8584caa73bUL, 0x3c6ef372fe94f82bUL, 0xa54ff53a5f1d36f1UL,
            0x510e527fade682d1UL, 0x9b05688c2b3e6c1fUL, 0x1f83d9abfb41bd6bUL, 0x5be0cd19137e2179UL };

        static readonly int[,] Sigma = {
            { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 },
            { 14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3 },
            { 11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9, 4 },
            { 7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8 },
            { 9, 0, 5, 7, 2, 4, 10, 15, 14, 1, 11, 12, 6, 8, 3, 13 },
            { 2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14, 1, 9 },
            { 12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11 },
            { 13, 11, 7, 14, 12, 1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10 },
            { 6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1, 4, 10, 5 },
            { 10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0 } };

        static ulong Rotr(ulong x, int n) { return (x >> n) | (x << (64 - n)); }

        // ---------------------------------------------------------------- BLAKE2b (unkeyed)
        static void Mix(ulong[] v, int a, int b, int c, int d, ulong x, ulong y)
        {
            v[a] = v[a] + v[b] + x; v[d] = Rotr(v[d] ^ v[a], 32);
            v[c] = v[c] + v[d];     v[b] = Rotr(v[b] ^ v[c], 24);
            v[a] = v[a] + v[b] + y; v[d] = Rotr(v[d] ^ v[a], 16);
            v[c] = v[c] + v[d];     v[b] = Rotr(v[b] ^ v[c], 63);
        }

        public static byte[] Blake2b(byte[] data, int outLength)
        {
            ulong[] h = (ulong[])Iv.Clone();
            h[0] ^= 0x01010000UL ^ (ulong)outLength;
            int blocks = data.Length == 0 ? 1 : (data.Length + 127) / 128;
            ulong[] m = new ulong[16];
            ulong[] v = new ulong[16];
            byte[] block = new byte[128];
            ulong counter = 0;
            for (int bi = 0; bi < blocks; bi++)
            {
                int off = bi * 128;
                int len = Math.Min(128, data.Length - off);
                Array.Clear(block, 0, 128);
                if (len > 0) Buffer.BlockCopy(data, off, block, 0, len);
                counter += (ulong)Math.Max(len, 0);
                for (int i = 0; i < 16; i++) m[i] = BitConverter.ToUInt64(block, i * 8);
                for (int i = 0; i < 8; i++) { v[i] = h[i]; v[i + 8] = Iv[i]; }
                v[12] ^= counter;
                if (bi == blocks - 1) v[14] = ~v[14];
                for (int r = 0; r < 12; r++)
                {
                    int s = r % 10;
                    Mix(v, 0, 4, 8, 12, m[Sigma[s, 0]], m[Sigma[s, 1]]);
                    Mix(v, 1, 5, 9, 13, m[Sigma[s, 2]], m[Sigma[s, 3]]);
                    Mix(v, 2, 6, 10, 14, m[Sigma[s, 4]], m[Sigma[s, 5]]);
                    Mix(v, 3, 7, 11, 15, m[Sigma[s, 6]], m[Sigma[s, 7]]);
                    Mix(v, 0, 5, 10, 15, m[Sigma[s, 8]], m[Sigma[s, 9]]);
                    Mix(v, 1, 6, 11, 12, m[Sigma[s, 10]], m[Sigma[s, 11]]);
                    Mix(v, 2, 7, 8, 13, m[Sigma[s, 12]], m[Sigma[s, 13]]);
                    Mix(v, 3, 4, 9, 14, m[Sigma[s, 14]], m[Sigma[s, 15]]);
                }
                for (int i = 0; i < 8; i++) h[i] ^= v[i] ^ v[i + 8];
            }
            byte[] full = new byte[64];
            for (int i = 0; i < 8; i++) Buffer.BlockCopy(BitConverter.GetBytes(h[i]), 0, full, i * 8, 8);
            byte[] result = new byte[outLength];
            Buffer.BlockCopy(full, 0, result, 0, outLength);
            return result;
        }

        // ---------------------------------------------------------------- Argon2
        static byte[] Concat(params byte[][] parts)
        {
            int n = 0;
            foreach (byte[] p in parts) n += p.Length;
            byte[] r = new byte[n];
            int o = 0;
            foreach (byte[] p in parts) { Buffer.BlockCopy(p, 0, r, o, p.Length); o += p.Length; }
            return r;
        }

        static byte[] Le32(int x) { return BitConverter.GetBytes(x); }

        // H' : variable-length hash of RFC 9106 section 3.3
        static byte[] HashPrime(int length, byte[] x)
        {
            if (length <= 64) return Blake2b(Concat(Le32(length), x), length);
            int r = (length + 31) / 32 - 2;
            byte[] v = Blake2b(Concat(Le32(length), x), 64);
            byte[] output = new byte[length];
            Buffer.BlockCopy(v, 0, output, 0, 32);
            int pos = 32;
            for (int i = 1; i < r; i++) { v = Blake2b(v, 64); Buffer.BlockCopy(v, 0, output, pos, 32); pos += 32; }
            byte[] last = Blake2b(v, length - 32 * r);
            Buffer.BlockCopy(last, 0, output, pos, last.Length);
            return output;
        }

        static ulong BlaMka(ulong x, ulong y) { return x + y + 2UL * (x & 0xFFFFFFFFUL) * (y & 0xFFFFFFFFUL); }

        static void Gb(ulong[] v, int a, int b, int c, int d)
        {
            v[a] = BlaMka(v[a], v[b]); v[d] = Rotr(v[d] ^ v[a], 32);
            v[c] = BlaMka(v[c], v[d]); v[b] = Rotr(v[b] ^ v[c], 24);
            v[a] = BlaMka(v[a], v[b]); v[d] = Rotr(v[d] ^ v[a], 16);
            v[c] = BlaMka(v[c], v[d]); v[b] = Rotr(v[b] ^ v[c], 63);
        }

        // Permutation P on 16 words given by their indexes
        static void Permute(ulong[] r, int i0, int i1, int i2, int i3, int i4, int i5, int i6, int i7,
                            int i8, int i9, int i10, int i11, int i12, int i13, int i14, int i15)
        {
            Gb(r, i0, i4, i8, i12); Gb(r, i1, i5, i9, i13); Gb(r, i2, i6, i10, i14); Gb(r, i3, i7, i11, i15);
            Gb(r, i0, i5, i10, i15); Gb(r, i1, i6, i11, i12); Gb(r, i2, i7, i8, i13); Gb(r, i3, i4, i9, i14);
        }

        // Compression G: output = (X xor Y) xor P(X xor Y) [xor previous output when withXor]
        static void Compress(ulong[] mem, int x, int y, int output, bool withXor, ulong[] r, ulong[] t)
        {
            for (int i = 0; i < 128; i++) { r[i] = mem[x + i] ^ mem[y + i]; t[i] = r[i]; }
            if (withXor) for (int i = 0; i < 128; i++) t[i] ^= mem[output + i];
            for (int i = 0; i < 8; i++)
            {
                int b = 16 * i;
                Permute(r, b, b + 1, b + 2, b + 3, b + 4, b + 5, b + 6, b + 7, b + 8, b + 9, b + 10, b + 11, b + 12, b + 13, b + 14, b + 15);
            }
            for (int i = 0; i < 8; i++)
            {
                int b = 2 * i;
                Permute(r, b, b + 1, b + 16, b + 17, b + 32, b + 33, b + 48, b + 49, b + 64, b + 65, b + 80, b + 81, b + 96, b + 97, b + 112, b + 113);
            }
            for (int i = 0; i < 128; i++) mem[output + i] = t[i] ^ r[i];
        }

        // Address block generation for the data-independent addressing (Argon2i / first half of Argon2id)
        static void NextAddresses(ulong[] work, ulong[] r, ulong[] t)
        {
            // work layout: [0..127] zero block, [128..255] input block, [256..383] address block.
            // address = G(zero, G(zero, input)); Compress reads its inputs before writing.
            work[128 + 6]++;
            Compress(work, 0, 128, 256, false, r, t);
            Compress(work, 0, 256, 256, false, r, t);
        }

        // type: 0 = Argon2d, 1 = Argon2i, 2 = Argon2id; memoryKiB: m; returns a tag of tagLength bytes
        public static byte[] Hash(int type, byte[] password, byte[] salt, byte[] secret, byte[] associatedData,
                                  int iterations, int memoryKiB, int parallelism, int tagLength)
        {
            byte[] h0 = Blake2b(Concat(Le32(parallelism), Le32(tagLength), Le32(memoryKiB), Le32(iterations), Le32(0x13), Le32(type),
                Le32(password.Length), password, Le32(salt.Length), salt, Le32(secret.Length), secret,
                Le32(associatedData.Length), associatedData), 64);
            int blocks = 4 * parallelism * (memoryKiB / (4 * parallelism));
            int laneLength = blocks / parallelism;
            int segmentLength = laneLength / 4;
            ulong[] mem = new ulong[blocks * 128];
            ulong[] r = new ulong[128];
            ulong[] t = new ulong[128];

            for (int lane = 0; lane < parallelism; lane++)
                for (int k = 0; k < 2; k++)
                {
                    byte[] block = HashPrime(1024, Concat(h0, Le32(k), Le32(lane)));
                    for (int i = 0; i < 128; i++) mem[(lane * laneLength + k) * 128 + i] = BitConverter.ToUInt64(block, i * 8);
                }

            ulong[] work = new ulong[384];
            for (int pass = 0; pass < iterations; pass++)
                for (int slice = 0; slice < 4; slice++)
                    for (int lane = 0; lane < parallelism; lane++)
                    {
                        bool independent = type == 1 || (type == 2 && pass == 0 && slice < 2);
                        if (independent)
                        {
                            Array.Clear(work, 0, 384);
                            work[128] = (ulong)pass; work[129] = (ulong)lane; work[130] = (ulong)slice;
                            work[131] = (ulong)blocks; work[132] = (ulong)iterations; work[133] = (ulong)type;
                        }
                        int start = 0;
                        if (pass == 0 && slice == 0)
                        {
                            start = 2;
                            if (independent) NextAddresses(work, r, t);
                        }
                        for (int index = start; index < segmentLength; index++)
                        {
                            int current = lane * laneLength + slice * segmentLength + index;
                            int previous = (current % laneLength == 0) ? current + laneLength - 1 : current - 1;
                            ulong pseudoRandom;
                            if (independent)
                            {
                                if (index % 128 == 0) NextAddresses(work, r, t);
                                pseudoRandom = work[256 + (index % 128)];
                            }
                            else
                            {
                                pseudoRandom = mem[previous * 128];
                            }
                            int refLane = (int)((pseudoRandom >> 32) % (ulong)parallelism);
                            if (pass == 0 && slice == 0) refLane = lane;
                            bool sameLane = refLane == lane;
                            long area;
                            if (pass == 0)
                            {
                                if (slice == 0) area = index - 1;
                                else area = sameLane ? (long)slice * segmentLength + index - 1 : (long)slice * segmentLength - (index == 0 ? 1 : 0);
                            }
                            else
                            {
                                area = sameLane ? (long)laneLength - segmentLength + index - 1 : (long)laneLength - segmentLength - (index == 0 ? 1 : 0);
                            }
                            ulong j1 = pseudoRandom & 0xFFFFFFFFUL;
                            ulong x = (j1 * j1) >> 32;
                            ulong y = ((ulong)area * x) >> 32;
                            long relative = area - 1 - (long)y;
                            long startPosition = (pass == 0) ? 0 : (slice == 3 ? 0 : (long)(slice + 1) * segmentLength);
                            int refIndex = (int)((startPosition + relative) % laneLength);
                            Compress(mem, previous * 128, (refLane * laneLength + refIndex) * 128, current * 128, pass != 0, r, t);
                        }
                    }

            ulong[] c = new ulong[128];
            for (int lane = 0; lane < parallelism; lane++)
                for (int i = 0; i < 128; i++) c[i] ^= mem[(lane * laneLength + laneLength - 1) * 128 + i];
            byte[] cb = new byte[1024];
            for (int i = 0; i < 128; i++) Buffer.BlockCopy(BitConverter.GetBytes(c[i]), 0, cb, i * 8, 8);
            return HashPrime(tagLength, cb);
        }
    }
}
