import os
import re

package_name = 'openclaw'
root_dir = 'lib'

# Pattern to match relative imports starting with ../
# It matches: import '.../ or import ".../
import_re = re.compile(r"import\s+['\"](?:\.\./)+")

def refactor_file(filepath):
    try:
        with open(filepath, 'r', encoding='utf-8', errors='ignore') as f:
            content = f.read()
        
        # Replace relative imports with absolute package imports
        new_content = import_re.sub(f"import 'package:{package_name}/", content)
        
        if new_content != content:
            # Save as UTF-8 without BOM
            with open(filepath, 'w', encoding='utf-8', newline='') as f:
                f.write(new_content)
            print(f"Refactored: {filepath}")
        else:
            # Just normalize encoding
            with open(filepath, 'w', encoding='utf-8', newline='') as f:
                f.write(content)
            # print(f"Normalized: {filepath}")
            
    except Exception as e:
        print(f"Error processing {filepath}: {e}")

for root, _, files in os.walk(root_dir):
    for file in files:
        if file.endswith('.dart'):
            refactor_file(os.path.join(root, file))

print("Refactoring complete.")
