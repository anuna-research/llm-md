<html>
<head>
  <meta charset="UTF-8">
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
      overflow-x: auto;
      border-radius: 4px; 
    }
    h1, h2, h3 { margin-top: 1.5em; }
  </style>
</head>
<body>
  ◊(->html doc #:splice? #t)
</body>
</html>
