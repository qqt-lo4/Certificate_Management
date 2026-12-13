// Native helper of PSSomeCryptoThings: AES-CTR key stream.
// Producing the counter blocks byte by byte is the slow part in PowerShell (one loop per
// 16-byte block); every SSH packet goes through here.
namespace PSSomeCryptoThings.Native
{
    using System;
    using System.Security.Cryptography;

    public static class AesCtr
    {
        // Encrypts or decrypts count bytes of data with the ECB encryptor and the counter; the
        // counter (big-endian) is moved forward in place, one step per block (partial included).
        public static byte[] Transform(ICryptoTransform ecbEncryptor, byte[] counter, byte[] data, int offset, int count)
        {
            int blockSize = counter.Length;
            int blocks = (count + blockSize - 1) / blockSize;
            byte[] counters = new byte[blocks * blockSize];
            for (int b = 0; b < blocks; b++)
            {
                Buffer.BlockCopy(counter, 0, counters, b * blockSize, blockSize);
                for (int j = blockSize - 1; j >= 0; j--)
                {
                    counter[j]++;
                    if (counter[j] != 0) break;
                }
            }
            byte[] stream = new byte[counters.Length];
            ecbEncryptor.TransformBlock(counters, 0, counters.Length, stream, 0);
            byte[] result = new byte[count];
            for (int i = 0; i < count; i++) result[i] = (byte)(data[offset + i] ^ stream[i]);
            return result;
        }
    }
}
