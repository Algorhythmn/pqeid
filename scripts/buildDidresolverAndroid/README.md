# Build the native Android library for the DID Resolver

Use the following command to build the native Android library for the DID Resolver using Docker:

```bash
./docker-build.sh ./pqeid-didresolver ./pqeid-didresolver-kotlin-android
```

The first argument is the path to the DID Resolver source code, and the second argument is the path to the DID Resolver Kotlin Android project where the native library will be copied after the build.
