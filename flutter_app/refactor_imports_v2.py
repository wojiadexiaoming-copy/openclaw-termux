import os
import re

package_name = 'openclaw'
root_dir = 'lib'

def get_absolute_package_path(current_file_path, relative_import_path):
    # current_file_path example: lib/services/bootstrap_service.dart
    # relative_import_path example: ../constants.dart
    
    # Get the directory of the current file
    current_dir = os.path.dirname(current_file_path) # e.g., lib/services
    
    # Resolve the relative path
    # relative_import_path might be like '../constants.dart' or '../../app.dart'
    # Splitting the relative import to count how many levels up it goes
    parts = relative_import_path.replace("'", "").replace('"', '').split('/')
    
    up_levels = 0
    for part in parts:
        if part == '..':
            up_levels += 1
        else:
            break
            
    # Remaining path after ../..
    remaining_path = '/'.join(parts[up_levels:])
    
    # Go up the directory tree
    target_dir_parts = current_dir.split(os.sep)
    for _ in range(up_levels):
        if target_dir_parts:
            target_dir_parts.pop()
            
    # Reconstruct the path from 'lib'
    # Everything after 'lib' is the internal package path
    # If the file is just in 'lib', the path is empty
    if 'lib' in target_dir_parts:
        lib_index = target_dir_parts.index('lib')
        internal_path_parts = target_dir_parts[lib_index+1:]
        if internal_path_parts:
            full_package_path = '/'.join(internal_path_parts) + '/' + remaining_path
        else:
            full_package_path = remaining_path
    else:
        full_package_path = remaining_path
        
    return f"import 'package:{package_name}/{full_package_path}'"

# Regex to capture the relative part
# Matches (import '../) or (import "../../)
import_pattern = re.compile(r"(import\s+['\"])((\.\./)+[^'\"]+)(['\"])")

def refactor_file(filepath):
    try:
        with open(filepath, 'r', encoding='utf-8', errors='ignore') as f:
            lines = f.readlines()
        
        new_lines = []
        changed = False
        for line in lines:
            match = import_pattern.search(line)
            if match:
                prefix = match.group(1) # import '
                relative_path = match.group(2) # ../constants.dart
                suffix = match.group(4) # '
                
                # Calculate correct package path
                new_import = get_absolute_package_path(filepath, relative_path)
                # Reconstruct the line
                new_line = import_pattern.sub(new_import, line)
                new_lines.append(new_line)
                changed = True
            else:
                new_lines.append(line)
        
        if changed:
            with open(filepath, 'w', encoding='utf-8', newline='') as f:
                f.writelines(new_lines)
            print(f"Corrected: {filepath}")
            
    except Exception as e:
        print(f"Error processing {filepath}: {e}")

for root, _, files in os.walk(root_dir):
    for file in files:
        if file.endswith('.dart'):
            refactor_file(os.path.join(root, file))

print("Smart Refactoring complete.")
