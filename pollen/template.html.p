<html>
<head>
  <meta charset="UTF-8">
  <meta http-equiv="content-type" content="text/html; charset=utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=0.8">
  <meta content="llm-md - a simple, powerful tool to use AI." name="description">
  <meta content="LLM, Markdown, Grammar, BNF" name="keywords">
  <meta content="Hugo O'Connor" name="author">
  <meta content="llm-md - Large Language Model Markdown" property="og:title">
  <meta content="llm-md - a simple, powerful tool to use AI." property="og:description">
  <meta content="documentation" property="og:type">
  <meta content="https://llm.md" property="og:url">
  <meta content="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/c2b1aa50-0938-4721-178f-da2109c93100/public" property="og:image">
  <meta content="image/avif" property="og:image:type">
  <meta content="1200" property="og:image:width">
  <meta content="630" property="og:image:height">
  <meta content="width=device-width, initial-scale=1" name="viewport">
  <title>◊(let ([title-content (select 'h1 doc)]) 
           (if (txexpr? title-content)
               (->html title-content)
    title-content))</title>
  <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/styles/default.min.css">
  <script src="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/highlight.min.js"></script>

  <!-- and it's easy to individually load additional languages -->
  <script src="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/languages/go.min.js"></script>

  <script>hljs.highlightAll();</script>

  <style>
    body { 
      max-width: 800px; 
      margin: 0 auto; 
      padding: 20px;
      font-family: system-ui, -apple-system, sans-serif;
      line-height: 1.5;
    }
    .margin-note { 
        float: right; 
        width: 200px; 
        margin-right: -250px;
        font-size: 0.9em;
        color: #555;
        font-style: italic;
        padding: 0.5em;
        background: #f9f9f9;
        border-left: 3px solid #ddd;
    }

    pre {
        background: #f5f5f5;
        padding: 10px;
        border-radius: 4px;
        white-space: pre-wrap;       /* CSS3 */
        word-wrap: break-word;       /* IE */
        overflow-wrap: break-word;   /* Modern browsers */
        overflow-x: auto;            /* Fallback if wrapping doesn't work well */
        max-width: 100%;             /* Ensure it doesn't exceed container width */
    }

    code {
        overflow-wrap: break-word;
        word-wrap: break-word;
        white-space: pre-wrap;
    }

    pre code {
        white-space: pre-wrap !important;   /* Override highlight.js styling */
    }
    h1, h2, h3 { margin-top: 1.5em; }
  </style>
</head>
<body>
  ◊(->html doc #:splice? #t)
</body>
</html>
