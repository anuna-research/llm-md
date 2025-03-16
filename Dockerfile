FROM racket/racket:8.16

# Set the working directory in the container
WORKDIR /usr/src/app

# Copy only the files needed for package installation
COPY ./info.rkt ./

# Install pandoc
RUN apt-get update && apt-get install -y pandoc

# Update and install packages in one layer
RUN raco pkg update -a && \
    raco pkg install --auto --no-docs

# Copy the rest of the application
COPY . .

# Run main.rkt when the container launches
CMD ["racket", "./main.rkt"]
