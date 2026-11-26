// PQEID: generates a composite (PQ/T hybrid) signing key pair with BouncyCastle 1.84.
// OpenSSL 3.5 has no LAMPS composites, hence Java. Run with the JDK 21 source launcher:
//   java -cp "<bc jars>" GenCompositeKey.java <out-prefix> [jca-alg]
// Writes <out-prefix>      PRIVATE KEY + PUBLIC KEY PEM blocks (for .env)
//        <out-prefix>.pub  PUBLIC KEY PEM block (for didtoolbox --assert / --auth)
import java.io.IOException;
import java.io.StringWriter;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.Key;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.PrivateKey;
import java.security.PublicKey;
import java.security.Security;
import java.security.Signature;
import org.bouncycastle.asn1.pkcs.PrivateKeyInfo;
import org.bouncycastle.asn1.x509.SubjectPublicKeyInfo;
import org.bouncycastle.jce.provider.BouncyCastleProvider;
import org.bouncycastle.openssl.PEMParser;
import org.bouncycastle.openssl.jcajce.JcaPEMKeyConverter;
import org.bouncycastle.openssl.jcajce.JcaPEMWriter;

public class GenCompositeKey {

    public static void main(String[] args) throws Exception {
        if (args.length < 1) {
            System.err.println("usage: GenCompositeKey <out-prefix> [jca-alg]");
            System.exit(2);
        }
        Path priv = Path.of(args[0]);
        Path pub = Path.of(args[0] + ".pub");
        String alg = args.length > 1 ? args[1] : "MLDSA65-ECDSA-P256-SHA512";
        if (Files.exists(priv) || Files.exists(pub)) {
            // DID keys: overwriting one silently breaks the published DID
            System.err.println("refusing to overwrite " + priv + " or " + pub);
            System.exit(3);
        }
        // BC's composite generator looks up its ML-DSA and EC parts by provider NAME
        Security.addProvider(new BouncyCastleProvider());

        KeyPair kp = KeyPairGenerator.getInstance(alg, "BC").generateKeyPair();
        Files.writeString(priv, pem(kp.getPrivate(), kp.getPublic()));
        Files.writeString(pub, pem(kp.getPublic()));
        selfCheck(priv, alg);
    }

    private static String pem(Key... keys) throws IOException {
        StringWriter sw = new StringWriter();
        try (JcaPEMWriter w = new JcaPEMWriter(sw)) {
            for (Key k : keys) {
                w.writeObject(k);
            }
        }
        return sw.toString();
    }

    /** Re-reads the file as nimbus does (PEMParser) and proves the pair signs and verifies. */
    private static void selfCheck(Path priv, String alg) throws Exception {
        PrivateKey sk = null;
        PublicKey pk = null;
        JcaPEMKeyConverter conv = new JcaPEMKeyConverter().setProvider("BC");
        try (PEMParser p = new PEMParser(Files.newBufferedReader(priv))) {
            for (Object o; (o = p.readObject()) != null; ) {
                if (o instanceof PrivateKeyInfo pki) sk = conv.getPrivateKey(pki);
                else if (o instanceof SubjectPublicKeyInfo spki) pk = conv.getPublicKey(spki);
            }
        }
        if (sk == null || pk == null) {
            throw new IllegalStateException("PEM must hold a PRIVATE and a PUBLIC block");
        }
        byte[] msg = "pqeid generator self-check".getBytes(StandardCharsets.UTF_8);
        Signature s = Signature.getInstance(alg, "BC");
        s.initSign(sk);
        s.update(msg);
        byte[] sig = s.sign();
        s.initVerify(pk);
        s.update(msg);
        if (!s.verify(sig)) {
            throw new IllegalStateException("self-check failed: the pair does not verify");
        }
        SubjectPublicKeyInfo spki = SubjectPublicKeyInfo.getInstance(pk.getEncoded());
        PrivateKeyInfo pki = PrivateKeyInfo.getInstance(sk.getEncoded());
        System.out.printf("OK alg=%s oid=%s pub=%d B priv=%d B sig=%d B%n", alg,
                spki.getAlgorithm().getAlgorithm(), spki.getPublicKeyData().getBytes().length,
                pki.getPrivateKey().getOctets().length, sig.length);
    }
}
