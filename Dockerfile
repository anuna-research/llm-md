FROM racket/racket:8.16

# Set the working directory in the container
WORKDIR /usr/src/app

# Copy only the files needed for package installation
COPY ./info.rkt ./

# Add deps for rsound and build tools
RUN apt-get update && apt-get install -y \
        libportaudio2 \
        portaudio19-dev \
        build-essential \
        gcc \
        libc6-dev \
        && rm -rf /var/lib/apt/lists/*
 

# Update and install packages in one layer
RUN raco pkg update -a && \
    raco pkg install --auto --no-docs

# Ensure rsound callbacks library is built
RUN raco setup rsound

# Copy the rest of the application
COPY . .

# Run cli.rkt when the container launches
CMD ["racket", "./src/cli.rkt"]
