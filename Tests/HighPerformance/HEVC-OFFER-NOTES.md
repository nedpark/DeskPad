# Optional single-picture HEVC offer

`AppleHPMediaOffer.make(videoProfile: .hevcSinglePicture)` sends one codec bank: identifier 100, two resolution variants, bank selector 14, and the AVC-labelled parameter string that goes with it. The mismatch between identifier and name is deliberate. Runtime observations of the reference map bank 100 to HEVC output and bank 123 to AVC. This code was written independently from those wire-field facts.

Both profiles set VideoSettings field 6 (`tilesPerFrame`) to 1 and turn off LTR. The reference defaults HEVC to 4 tiles, but it explicitly allows overriding field 6 to 1 and says the server honors that. So the offer asks for a specific profile. It doesn't prove that every Mac will honor it, or that every iPad can decode its chroma format.

Field 6 in the media answer's video description is the negotiated tile count; a single-picture renderer must reject anything but 1. The root parser already accepts payload type 100, but the transport and pipeline must choose HEVC explicitly and validate the actual NAL and SPS format. Creating a 6K encoder successfully doesn't test the decoder.

No host display geometry or scaling request is added. Header flags stay big endian (BE5), because the runtime reference documents a byte swap at the agent IPC boundary. The RFC's little-endian reading, based only on how the host loads the word, is contradicted by its own runtime observations.

`python3 Tests/HighPerformance/run-offer.py` parses both generated Swift offers independently with plistlib, zlib and a Python protobuf decoder. It checks bank identifiers, selector and count, single picture, disabled LTR, the audio profile, header framing and fresh random keys. It doesn't touch the network or the Keychain.
