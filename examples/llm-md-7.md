### context >>>
system = "You are a helpful programming assistant."
model = "urn:llm:anthropic:claude-3-7-sonnet-20250219"

### user >>> 
How can I implement a simple linked list in Python?

### Assistant >>>

# Implementing a Simple Linked List in Python

A linked list is a data structure consisting of nodes, where each node contains data and a reference to the next node in the sequence.

Here's how to implement a simple linked list in Python:

```python
class Node:
    def __init__(self, data):
        self.data = data
        self.next = None

class LinkedList:
    def __init__(self):
        self.head = None
    
    def is_empty(self):
        return self.head is None
    
    def append(self, data):
        new_node = Node(data)
        if self.is_empty():
            self.head = new_node
            return
        
        current = self.head
        while current.next:
            current = current.next
        current.next = new_node
    
    def prepend(self, data):
        new_node = Node(data)
        new_node.next = self.head
        self.head = new_node
    
    def delete(self, data):
        if self.is_empty():
            return
        
        # If head node itself holds the data to be deleted
        if self.head.data == data:
            self.head = self.head.next
            return
        
        # Search for the data to delete, keep track of previous node
        current = self.head
        while current.next and current.next.data != data:
            current = current.next
            
        # If data was found, delete it
        if current.next:
            current.next = current.next.next
    
    def display(self):
        elements = []
        current = self.head
        while current:
            elements.append(current.data)
            current = current.next
        return elements
```

## Example Usage:

```python
# Create a new linked list
my_list = LinkedList()

# Add elements
my_list.append(10)
my_list.append(20)
my_list.append(30)
my_list.prepend(5)

# Display the list
print(my_list.display())  # Output: [5, 10, 20, 30]

# Delete an element
my_list.delete(20)
print(my_list.display())  # Output: [5, 10, 30]
```

This implementation includes basic operations:
- `append()`: Add an element to the end of the list
- `prepend()`: Add an element to the beginning of the list
- `delete()`: Remove an element with specific data
- `display()`: Show all elements in the list

You can extend this implementation with additional methods like `insert_after()`, `search()`, or `get_length()` depending on your needs.
