// Native helper of PSSomeCryptoThings: bcrypt_pbkdf, the key derivation of passphrase-protected
// OpenSSH private keys (16 rounds by default: about 40 s in PowerShell, well under a second here).
// The Blowfish initial state (hexadecimal digits of pi) is passed by the caller.
namespace PSSomeCryptoThings.Native
{
    using System;
    using System.Security.Cryptography;

    public static class Bcrypt
    {
        static uint F(uint[] s, uint x)
        {
            return ((s[x >> 24] + s[256 + ((x >> 16) & 0xFF)]) ^ s[512 + ((x >> 8) & 0xFF)]) + s[768 + (x & 0xFF)];
        }

        static void Encipher(uint[] p, uint[] s, ref uint left, ref uint right)
        {
            uint l = left ^ p[0];
            uint r = right;
            for (int i = 1; i <= 16; i += 2)
            {
                r ^= F(s, l) ^ p[i];
                l ^= F(s, r) ^ p[i + 1];
            }
            left = r ^ p[17];
            right = l;
        }

        // Blowfish_expandstate (data != null) / Blowfish_expand0state (data == null), 16-word key
        static void Expand(uint[] p, uint[] s, uint[] key, uint[] data)
        {
            for (int i = 0; i < 18; i++) p[i] ^= key[i % 16];
            uint l = 0, r = 0;
            int d = 0;
            for (int i = 0; i < 18; i += 2)
            {
                if (data != null) { l ^= data[d]; r ^= data[d + 1]; d = (d + 2) % 16; }
                Encipher(p, s, ref l, ref r);
                p[i] = l; p[i + 1] = r;
            }
            for (int i = 0; i < 1024; i += 2)
            {
                if (data != null) { l ^= data[d]; r ^= data[d + 1]; d = (d + 2) % 16; }
                Encipher(p, s, ref l, ref r);
                s[i] = l; s[i + 1] = r;
            }
        }

        static uint[] ToWords(byte[] b)
        {
            uint[] w = new uint[b.Length / 4];
            for (int i = 0; i < w.Length; i++)
                w[i] = ((uint)b[4 * i] << 24) | ((uint)b[4 * i + 1] << 16) | ((uint)b[4 * i + 2] << 8) | b[4 * i + 3];
            return w;
        }

        static byte[] Hash(byte[] sha2pass, byte[] sha2salt, uint[] p0, uint[] s0)
        {
            uint[] p = (uint[])p0.Clone();
            uint[] s = (uint[])s0.Clone();
            uint[] pass = ToWords(sha2pass);
            uint[] salt = ToWords(sha2salt);
            Expand(p, s, pass, salt);
            for (int i = 0; i < 64; i++) { Expand(p, s, salt, null); Expand(p, s, pass, null); }
            uint[] c = ToWords(System.Text.Encoding.ASCII.GetBytes("OxychromaticBlowfishSwatDynamite"));
            for (int i = 0; i < 64; i++)
                for (int j = 0; j < 8; j += 2) Encipher(p, s, ref c[j], ref c[j + 1]);
            byte[] o = new byte[32];
            for (int i = 0; i < 8; i++)
            {
                o[4 * i] = (byte)c[i]; o[4 * i + 1] = (byte)(c[i] >> 8);
                o[4 * i + 2] = (byte)(c[i] >> 16); o[4 * i + 3] = (byte)(c[i] >> 24);
            }
            return o;
        }

        public static byte[] Pbkdf(byte[] pass, byte[] salt, int keyLength, int rounds, uint[] p0, uint[] s0)
        {
            int stride = (keyLength + 31) / 32;
            int amount = (keyLength + stride - 1) / stride;
            byte[] key = new byte[keyLength];
            int remaining = keyLength;
            using (SHA512 sha = SHA512.Create())
            {
                byte[] sha2pass = sha.ComputeHash(pass);
                for (int count = 1; remaining > 0; count++)
                {
                    byte[] countSalt = new byte[salt.Length + 4];
                    Buffer.BlockCopy(salt, 0, countSalt, 0, salt.Length);
                    countSalt[salt.Length] = (byte)(count >> 24); countSalt[salt.Length + 1] = (byte)(count >> 16);
                    countSalt[salt.Length + 2] = (byte)(count >> 8); countSalt[salt.Length + 3] = (byte)count;
                    byte[] tmp = Hash(sha2pass, sha.ComputeHash(countSalt), p0, s0);
                    byte[] output = (byte[])tmp.Clone();
                    for (int r = 1; r < rounds; r++)
                    {
                        tmp = Hash(sha2pass, sha.ComputeHash(tmp), p0, s0);
                        for (int k = 0; k < 32; k++) output[k] ^= tmp[k];
                    }
                    if (amount > remaining) amount = remaining;
                    int i;
                    for (i = 0; i < amount; i++)
                    {
                        int dest = i * stride + (count - 1);
                        if (dest >= keyLength) break;
                        key[dest] = output[i];
                    }
                    remaining -= i;
                }
            }
            return key;
        }
    }
}
