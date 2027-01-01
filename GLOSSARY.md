# hagel

Small programs that let spare CPU do the work of small models: embeddings, reranking and speech to text.

## Language

**hagel**:
The application and the project. It comes in variants, one for each model: EmbeddingGemma 2, Lupe and TinyASR.

**Call**:
What a caller sends to a program over HTTP. The log and the metrics say "request", as is the custom there.
_Avoid_: request

**Talk**:
One open connection with TinyASR that writes while somebody speaks.
_Avoid_: session

**Image**:
A container image. Never a picture.

**Text build, media build**:
The two forms of EmbeddingGemma 2. The first takes only text, the second also pictures, sound and video.
_Avoid_: text image, media image

**Picture**:
A still picture that a caller sends. The API's field is called `image_url`.
_Avoid_: image

**Sound**:
Anything that can be heard, speech or not. The API's field is called `input_audio`.
_Avoid_: audio

**Film**:
A whole video file, such as an MP4. "Video" also covers a list of frames.
_Avoid_: video, when only the file is meant

**Frame**:
One picture out of a film.
_Avoid_: picture, still

**Query**:
What Lupe judges documents against, often a question.
_Avoid_: question

**Document**:
A text that Lupe puts in order for a query, often a part of a longer one.
_Avoid_: passage

**Recognizer**:
One of the many small models in TinyASR that turn speech into words.
_Avoid_: recogniser, engine
