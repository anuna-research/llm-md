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
  <meta content="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/209239ed-4b66-4ed6-8d4a-c1fa00d93300/public" property="og:image">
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
  <script src="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/languages/go.min.js"></script>
  <script>hljs.highlightAll();</script>
  
  <!-- Import Funnel Sans font -->
  <link rel="stylesheet" href="https://use.typekit.net/oov2wcw.css">

 
  <style>
    :root {
      --black: #000000;
      --white: #FFFFFF;
      --dark-gray: #1A1A1A;
      --medium-gray: #333333;
      --light-gray: #C1BEC1;
      --brand-purple: #7600FF;
      --light-purple: #DBD3FC;
    }
    
    body { 
      max-width: 800px; 
      margin: 0 auto; 
      padding: 20px;
      font-family: "funnel-sans", system-ui, -apple-system, sans-serif;
      line-height: 1.5;
      color: var(--dark-gray);
      background-color: var(--white);
      min-height: 100vh;
      display: flex;
      flex-direction: column;
    }
    
    .header {
      display: flex;
      align-items: center;
      margin-bottom: 2rem;
      border-bottom: 1px solid var(--light-gray);
      padding-bottom: 1rem;
    }
    
    .logo {
      height: 60px;
      margin-right: 1rem;
    }
    
    .margin-note { 
      float: right; 
      width: 200px; 
      margin-right: -250px;
      font-size: 0.9em;
      color: var(--medium-gray);
      font-style: italic;
      padding: 0.8em;
      background: var(--light-purple);
      border-left: 3px solid var(--brand-purple);
      border-radius: 2px;
    }

    pre {
      background: var(--light-gray);
      padding: 15px;
      border-radius: 4px;
      white-space: pre-wrap;
      word-wrap: break-word;
      overflow-wrap: break-word;
      overflow-x: auto;
      max-width: 100%;
      border-left: 4px solid var(--brand-purple);
    }

    code {
      overflow-wrap: break-word;
      word-wrap: break-word;
      white-space: pre-wrap;
      font-family: monospace;
    }

    pre code {
      white-space: pre-wrap !important;
    }
    
    h1, h2, h3, h4, h5, h6 {
      color: var(--black);
      font-weight: 600;
    }
    
    h1 { 
      margin-top: 1.5em; 
      font-size: 2.2rem;
      border-bottom: 2px solid var(--brand-purple);
      padding-bottom: 0.3em;
    }
    
    h2 {
      margin-top: 1.5em;
      font-size: 1.8rem;
      color: var(--medium-gray);
    }
    
    h3 {
      margin-top: 1.5em;
      font-size: 1.4rem;
      color: var(--medium-gray);
    }
    
    a {
      color: var(--brand-purple);
      text-decoration: none;
    }
    
    a:hover {
      text-decoration: underline;
    }
    
    blockquote {
      border-left: 4px solid var(--light-purple);
      padding-left: 1em;
      margin-left: 0;
      color: var(--medium-gray);
      background-color: var(--white);
    }
    
    table {
      border-collapse: collapse;
      width: 100%;
      margin: 1em 0;
    }
    
    th, td {
      padding: 8px 12px;
      border: 1px solid var(--light-gray);
    }
    
    th {
      background-color: var(--light-purple);
      color: var(--dark-gray);
      font-weight: 600;
    }
    
    tr:nth-child(even) {
      background-color: #f9f9f9;
    }
    
    img {
      max-width: 100%;
      height: auto;
    }
    
    .callout {
      background-color: var(--light-purple);
      border-left: 4px solid var(--brand-purple);
      padding: 1em;
      margin: 1em 0;
      border-radius: 4px;
    }
    
   .content {
      flex: 1;
    }
    
    .footer {
      margin-top: 3rem;
      text-align: center;
      color: var(--white);
      background-color: var(--black);
      padding: 1.5rem 0;
    }
    
    .footer a {
      color: var(--white);
      font-weight: bold;
    }
    
    .footer a:hover {
      color: var(--light-purple);
    }
    
    @media (max-width: 900px) {
      .margin-note {
        float: none;
        width: auto;
        margin: 1em 0;
        background: var(--light-purple);
      }
    }
  </style>
</head>
<body>
  <div class="container">
    <div class="header">
      <img src="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/acb69a16-9d1d-4011-71fe-fc3298f65600/public" alt="llm-md logo" class="logo">
    </div>
    
    <div class="content">
      ◊(->html doc #:splice? #t)
    </div>
</div>
</body>
</html>
