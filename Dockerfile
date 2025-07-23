FROM racket/racket:8.16

# Set the working directory in the container
WORKDIR /usr/src/app

# Add deps for rsound
RUN apt-get update && apt-get install -y \
        libportaudio2 \
        portaudio19-dev \
        && rm -rf /var/lib/apt/lists/*

# Copy the application
COPY . .

# Update and install packages in one layer
RUN raco pkg update -a && \
    raco pkg install --auto --no-docs .

# Run cli.rkt when the container launches
CMD ["racket", "./src/cli.rkt"]
