/*
 *   Copyright (c) 2025 Robin E. R. Davies
 *   All rights reserved.

 *   Permission is hereby granted, free of charge, to any person obtaining a copy
 *   of this software and associated documentation files (the "Software"), to deal
 *   in the Software without restriction, including without limitation the rights
 *   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 *   copies of the Software, and to permit persons to whom the Software is
 *   furnished to do so, subject to the following conditions:

 *   The above copyright notice and this permission notice shall be included in all
 *   copies or substantial portions of the Software.

 *   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 *   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 *   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 *   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 *   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 *   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 *   SOFTWARE.
 */

// thumbname:

//  ffmpeg -i 01\ Once\ in\ Royal\ David\'s\ City.mp3 -filter:v scale=-2:250 -an output.jpeg

#include "FfmpegDecoderStream.hpp"
#include <stdexcept>

// Windows build: ffmpeg is run through fork/exec on Linux. Files that need ffmpeg (mp3, ogg and others
// without a built-in decoder) are not supported here; wav and flac are read by the built-in decoders.

using namespace toob;

static const char *const kNoFfmpeg = "This audio format is not supported on Windows.";

size_t FfmpegDecoderStream::currentFrame() const
{
    return currentFrame_;
}

void FfmpegDecoderStream::open(const std::filesystem::path &, int, uint32_t, double)
{
    throw std::runtime_error(kNoFfmpeg);
}

void FfmpegDecoderStream::openLoop(const std::filesystem::path &, int, uint32_t, const LoopParameters &)
{
    throw std::runtime_error(kNoFfmpeg);
}

size_t FfmpegDecoderStream::read(float **, size_t)
{
    return 0;
}

FfmpegDecoderStream::~FfmpegDecoderStream()
{
}

void FfmpegDecoderStream::close()
{
}

AudioFileMetadata::AudioFileMetadata(const std::filesystem::path &)
{
    throw std::runtime_error(kNoFfmpeg);
}

AudioFileMetadata toob::GetAudioFileMetadata(const std::filesystem::path &path)
{
    return AudioFileMetadata(path);
}

double toob::GetAudioFileDuration(const std::filesystem::path &path)
{
    return GetAudioFileMetadata(path).getDuration();
}
