# Design Guide for Domain-Specific Languages

## 1. Language Purpose
1.1. Identify language uses early - Determine whether the DSL will be used for documentation, code generation, testing, verification, or simulation.
1.2. Ask questions about users and processes - Identify who will model, review, and use the DSL and how it fits in the development process.
1.3. Maintain language consistency - Ensure all features contribute to the DSL's purpose; remove any that don't.

## 2. Language Realization
2.1. Choose textual or graphical representation carefully - Weigh the advantages of each approach based on domain needs and user preferences.
2.2. Compose existing languages when possible - Reuse established languages through embedding or composition rather than reinventing.
2.3. Reuse existing language definitions - Start from established language definitions to save time and leverage proven designs.
2.4. Adopt existing type systems - Avoid creating new type systems; reuse well-documented, established ones.

## 3. Language Content
3.1. Include only necessary domain concepts - Reflect only those domain artifacts needed for the DSL's intended use.
3.2. Keep the language simple - Minimize complexity to enhance understandability and reduce adoption barriers.
3.3. Avoid unnecessary generality - Design only what is necessary; resist adding "just in case" generalizations.
3.4. Limit the number of language elements - Use sublanguages or libraries to manage complexity while keeping the core language small.
3.5. Eliminate conceptual redundancy - Avoid having multiple language constructs that express the same concept.
3.6. Ensure language elements generate efficient code - Avoid elements that would lead to inefficient implementation.

## 4. Concrete Syntax
4.1. Adopt existing domain notations - Use notations already familiar to domain experts rather than inventing new ones.
4.2. Use intuitive, descriptive notations - Choose symbols and keywords that align with their intended meaning.
4.3. Make language elements visually distinguishable - Ensure different elements have clearly distinct representations.
4.4. Apply syntactic sugar judiciously - Balance readability improvements against excessive verbosity.
4.5. Support comments and documentation - Allow users to document and explain their models through comments.
4.6. Provide organizational structures - Support hierarchical organization of models through packages and file organization.
4.7. Balance compactness and comprehensibility - Find the right balance between brevity for writers and clarity for readers.
4.8. Maintain consistent style - Use the same look-and-feel throughout the language and related languages.
4.9. Define usage conventions - Create style guidelines for aspects not enforced by language syntax.

## 5. Abstract Syntax
5.1. Align abstract and concrete syntax - Ensure the internal representation closely follows the user-facing syntax.
5.2. Separate layout from semantics - Don't let visual formatting affect the meaning of the model.
5.3. Support modularity - Enable decomposition of systems into separately definable pieces.
5.4. Provide interface mechanisms - Include concepts that support information hiding and modular development.

## Conclusion
These guidelines should be weighted according to your specific project context, intended users, and domain characteristics. Some guidelines may conflict with others, requiring careful balancing. For small DSLs or rapid prototyping, some guidelines (especially those related to modularity) may be less critical. The decision to reuse existing languages versus building from scratch is particularly important and should be made early based on domain needs and project constraints.

Guidelines taken from;

@misc{karsai2014designguidelinesdomainspecific,
      title={Design Guidelines for Domain Specific Languages}, 
      author={Gabor Karsai and Holger Krahn and Claas Pinkernell and Bernhard Rumpe and Martin Schindler and Steven Völkel},
      year={2014},
      eprint={1409.2378},
      archivePrefix={arXiv},
      primaryClass={cs.SE},
      url={https://arxiv.org/abs/1409.2378}, 
}
